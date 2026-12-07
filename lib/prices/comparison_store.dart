import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/formatters.dart';
import '../data/investment_repository.dart';
import '../models/comparison_settings.dart';
import '../models/purchase.dart';
import '../models/sale.dart';
import 'price_service.dart';
import 'price_store.dart';

enum ComparisonStatus {
  /// Comparación desactivada.
  off,

  /// La compra es de hoy: todavía no hay un cierre contra el cual comparar.
  sameDay,

  /// El activo es la propia acción de referencia: no hay nada que comparar.
  sameStock,
  loading,
  error,
  ready,
}

/// Resultado de comparar una compra con la acción de referencia.
class ComparisonResult {
  const ComparisonResult(
    this.status, {
    this.refTicker,
    this.myPct,
    this.refPct,
    this.error,
  });

  final ComparisonStatus status;
  final String? refTicker;

  /// Rendimiento % de tu compra (precio actual contra precio de compra).
  final double? myPct;

  /// Rendimiento % de la referencia desde el cierre del día de tu compra.
  final double? refPct;
  final String? error;

  /// Diferencia en puntos porcentuales: tu rendimiento menos el de la
  /// referencia (negativo si la referencia rindió más).
  double? get diff =>
      (myPct != null && refPct != null) ? myPct! - refPct! : null;
}

/// Comparación de cada compra con una acción de referencia (EE.UU.).
///
/// Porcentajes tal cual: cada activo se mide en su propia moneda y sin
/// comisiones. La referencia se mide desde el CIERRE del día de la compra.
class ComparisonStore extends ChangeNotifier {
  ComparisonStore._();

  static final ComparisonStore instance = ComparisonStore._();

  ComparisonSettings _settings = const ComparisonSettings();
  StreamSubscription<ComparisonSettings>? _sub;
  List<Purchase> _purchases = const [];
  List<Sale> _sales = const [];

  /// Cierres históricos de la referencia ya obtenidos, por clave TICKER_fecha.
  final Map<String, double> _closes = {};
  final Map<String, String> _errors = {};
  final Set<String> _loading = {};

  ComparisonSettings get settings => _settings;

  /// Acción de referencia en uso, o null si la comparación está apagada.
  String? get reference => _settings.active ? _settings.selected : null;

  /// Empieza a escuchar la configuración guardada del usuario.
  void start() {
    _sub ??= InvestmentRepository.instance.watchComparison().listen(
      (settings) {
        _settings = settings;
        PriceStore.instance.setReference(reference);
        _ensureAll();
        notifyListeners();
      },
      onError: (_) {},
    );
  }

  // ------------------------------------------------------ Configuración

  Future<void> _save(ComparisonSettings next) =>
      InvestmentRepository.instance.saveComparison(next);

  /// El check del Home. Solo se puede activar si hay una acción elegida.
  Future<void> setEnabled(bool value) =>
      _save(_settings.copyWith(enabled: value));

  Future<void> select(String ticker, {bool enable = false}) => _save(
        _settings.copyWith(selected: ticker, enabled: enable ? true : null),
      );

  /// Agrega un ticker a la lista y lo deja elegido.
  Future<void> addAndSelect(String ticker, {bool enable = false}) {
    final list = _settings.tickers.contains(ticker)
        ? _settings.tickers
        : [..._settings.tickers, ticker];
    return _save(
      _settings.copyWith(
        tickers: list,
        selected: ticker,
        enabled: enable ? true : null,
      ),
    );
  }

  /// Si se quita la acción elegida, la comparación se apaga sola.
  Future<void> removeTicker(String ticker) {
    final list = _settings.tickers.where((t) => t != ticker).toList();
    return _save(
      _settings.copyWith(
        tickers: list,
        clearSelected: _settings.selected == ticker,
      ),
    );
  }

  // -------------------------------------------------------- Históricos

  static String _key(String ref, DateTime date) => '${ref}_${ymd(date)}';

  static bool _isPast(DateTime date) =>
      dateOnly(date).isBefore(dateOnly(DateTime.now()));

  /// Indica qué compras seguir (las del Home).
  void watch(List<Purchase> purchases) {
    _purchases = purchases;
    _ensureAll();
  }

  void _ensureAll() {
    final ref = reference;
    if (ref == null) return;
    for (final p in _purchases) {
      if (_same(p.ticker, ref)) continue;
      if (_isPast(p.purchaseDate)) _ensure(ref, p.purchaseDate);
    }
    for (final s in _sales) {
      if (_same(s.ticker, ref)) continue;
      if (!dateOnly(s.saleDate).isAfter(dateOnly(s.buyDate))) continue;
      _ensure(ref, s.buyDate);
      if (_isPast(s.saleDate)) _ensure(ref, s.saleDate);
    }
  }

  static bool _same(String a, String b) =>
      a.trim().toUpperCase() == b.trim().toUpperCase();

  /// Indica qué ventas comparar (las de la pantalla Ventas).
  void watchSales(List<Sale> sales) {
    _sales = sales;
    _ensureAll();
  }

  /// Reintenta los cierres históricos de una venta.
  void retrySale(Sale sale) {
    final ref = reference;
    if (ref == null) return;
    _errors.remove(_key(ref, sale.buyDate));
    _errors.remove(_key(ref, sale.saleDate));
    _ensureAll();
  }

  Future<void> _ensure(String ref, DateTime date) async {
    final key = _key(ref, date);
    if (_closes.containsKey(key) || _loading.contains(key)) return;

    _loading.add(key);
    _errors.remove(key);
    notifyListeners();
    try {
      _closes[key] = await PriceService.instance.usCloseOn(ref, date);
    } catch (e) {
      _errors[key] = '$e';
    }
    _loading.remove(key);
    notifyListeners();
  }

  /// Reintenta una consulta histórica que había fallado.
  void retry(Purchase purchase) {
    final ref = reference;
    if (ref == null) return;
    _errors.remove(_key(ref, purchase.purchaseDate));
    _ensure(ref, purchase.purchaseDate);
  }

  /// Cierre de la referencia en un día (lo usa la pantalla de venta).
  /// Los días pasados quedan guardados; el de hoy es el precio actual.
  Future<double> closeOn(String ref, DateTime date) async {
    final key = _key(ref, date);
    final past = _isPast(date);
    final cached = _closes[key];
    if (past && cached != null) return cached;

    final value = await PriceService.instance.usCloseOn(ref, date);
    if (past) _closes[key] = value;
    return value;
  }

  // --------------------------------------------------------- Resultado

  ComparisonResult resultFor(Purchase p) {
    final ref = reference;
    if (ref == null) return const ComparisonResult(ComparisonStatus.off);
    if (_same(p.ticker, ref)) {
      return ComparisonResult(ComparisonStatus.sameStock, refTicker: ref);
    }

    if (!_isPast(p.purchaseDate)) {
      return ComparisonResult(ComparisonStatus.sameDay, refTicker: ref);
    }

    final key = _key(ref, p.purchaseDate);
    final buyClose = _closes[key];
    if (buyClose == null) {
      final error = _errors[key];
      return error != null
          ? ComparisonResult(ComparisonStatus.error, refTicker: ref, error: error)
          : ComparisonResult(ComparisonStatus.loading, refTicker: ref);
    }

    final prices = PriceStore.instance;
    final refResult = prices.referenceResult;
    final refQuote = refResult?.quote;
    if (refQuote == null) {
      return refResult?.error != null
          ? ComparisonResult(
              ComparisonStatus.error,
              refTicker: ref,
              error: 'No pudimos obtener el precio de $ref: ${refResult!.error}',
            )
          : ComparisonResult(ComparisonStatus.loading, refTicker: ref);
    }

    final mineResult = prices.resultFor(p);
    final mine = mineResult?.quote;
    if (mine == null) {
      return mineResult?.error != null
          ? ComparisonResult(
              ComparisonStatus.error,
              refTicker: ref,
              error: 'Falta el precio actual de ${p.ticker}.',
            )
          : ComparisonResult(ComparisonStatus.loading, refTicker: ref);
    }

    return ComparisonResult(
      ComparisonStatus.ready,
      refTicker: ref,
      myPct: (mine.price / p.pricePerShare - 1) * 100,
      refPct: (refQuote.price / buyClose - 1) * 100,
    );
  }

  /// Comparación VIVA de una venta: se mide con la referencia que esté
  /// elegida hoy, entre el cierre del día de la compra y el del día de la
  /// venta (o el precio actual, si se vendió hoy).
  ComparisonResult resultForSale(Sale s) {
    final ref = reference;
    if (ref == null) return const ComparisonResult(ComparisonStatus.off);
    if (_same(s.ticker, ref)) {
      return ComparisonResult(ComparisonStatus.sameStock, refTicker: ref);
    }
    if (!dateOnly(s.saleDate).isAfter(dateOnly(s.buyDate))) {
      return ComparisonResult(ComparisonStatus.sameDay, refTicker: ref);
    }

    final buyKey = _key(ref, s.buyDate);
    final salePast = _isPast(s.saleDate);
    final saleKey = _key(ref, s.saleDate);

    final buyClose = _closes[buyKey];
    final double? sellClose = salePast
        ? _closes[saleKey]
        : PriceStore.instance.referenceResult?.quote?.price;

    if (buyClose == null || sellClose == null) {
      final error = _errors[buyKey] ??
          (salePast
              ? _errors[saleKey]
              : PriceStore.instance.referenceResult?.error);
      return error != null
          ? ComparisonResult(ComparisonStatus.error, refTicker: ref, error: error)
          : ComparisonResult(ComparisonStatus.loading, refTicker: ref);
    }

    return ComparisonResult(
      ComparisonStatus.ready,
      refTicker: ref,
      myPct: s.resultPct,
      refPct: (sellClose / buyClose - 1) * 100,
    );
  }

  /// Se llama al cerrar sesión.
  void clear() {
    _sub?.cancel();
    _sub = null;
    _settings = const ComparisonSettings();
    _purchases = const [];
    _sales = const [];
    _closes.clear();
    _errors.clear();
    _loading.clear();
  }
}
