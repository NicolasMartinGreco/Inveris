import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/enums.dart';
import '../models/purchase.dart';
import 'price_service.dart';
import 'quote.dart';

/// Resultado de consultar un precio: el precio, el motivo del error, o ambos
/// (si falló una actualización pero ya había un precio anterior).
class QuoteResult {
  const QuoteResult({this.quote, this.error});

  final Quote? quote;
  final String? error;
}

/// Precios en vivo de la cartera. Se actualiza solo cada minuto mientras el
/// Home está abierto y también a pedido (deslizando hacia abajo).
class PriceStore extends ChangeNotifier {
  PriceStore._();

  static final PriceStore instance = PriceStore._();

  static const Duration _autoRefresh = Duration(seconds: 60);

  final Map<String, QuoteResult> _results = {};
  List<Purchase> _watched = const [];
  String _signature = '';
  Timer? _timer;
  bool _refreshing = false;
  double? _fxToday;
  String? _fxError;
  DateTime? _lastUpdate;

  /// Acción de referencia de la comparación (EE.UU.), si está activa.
  String? _reference;
  bool _refreshAgain = false;

  String? get reference => _reference;

  QuoteResult? get referenceResult => _reference == null
      ? null
      : _results[_key(Market.us, AssetType.stock, _reference!)];

  /// Cambia la acción de referencia y trae su precio.
  void setReference(String? ticker) {
    if (ticker == _reference) return;
    _reference = ticker;
    if (_refreshing) {
      _refreshAgain = true; // se vuelve a consultar al terminar esta vuelta
    } else {
      refresh();
    }
    notifyListeners();
  }

  bool get refreshing => _refreshing;
  double? get fxToday => _fxToday;
  String? get fxError => _fxError;
  DateTime? get lastUpdate => _lastUpdate;

  static String _key(Market market, AssetType type, String ticker) =>
      '${market.name}:${type.name}:$ticker';

  static String _keyOf(Purchase p) => _key(p.market, p.assetType, p.ticker);

  /// Los CEDEARs también consultan la acción original en EE.UU.
  static String _underlyingKey(Purchase p) =>
      _key(Market.us, AssetType.stock, p.ticker);

  QuoteResult? resultFor(Purchase p) => _results[_keyOf(p)];

  QuoteResult? underlyingFor(Purchase p) => _results[_underlyingKey(p)];

  /// Indica qué compras seguir. Solo consulta si cambió el conjunto.
  void watch(List<Purchase> purchases) {
    _watched = purchases;
    final signature =
        (purchases.map((p) => '${p.id}|${_keyOf(p)}').toList()..sort()).join(',');
    if (signature == _signature) return;
    _signature = signature;
    refresh();
  }

  void startAutoRefresh() {
    _timer ??= Timer.periodic(_autoRefresh, (_) => refresh());
  }

  void stopAutoRefresh() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> refresh() async {
    if (_refreshing || (_watched.isEmpty && _reference == null)) return;
    _refreshing = true;
    notifyListeners();

    final loaders = <String, Future<Quote> Function()>{};
    for (final p in _watched) {
      loaders[_keyOf(p)] =
          () => PriceService.instance.quote(p.market, p.assetType, p.ticker);
      if (p.assetType == AssetType.cedear) {
        loaders[_underlyingKey(p)] = () => PriceService.instance.usQuote(p.ticker);
      }
    }

    final ref = _reference;
    if (ref != null) {
      loaders[_key(Market.us, AssetType.stock, ref)] =
          () => PriceService.instance.usQuote(ref);
    }

    await Future.wait([
      for (final entry in loaders.entries) _load(entry.key, entry.value),
      _loadFx(),
    ]);

    _lastUpdate = DateTime.now();
    _refreshing = false;
    notifyListeners();

    if (_refreshAgain) {
      _refreshAgain = false;
      refresh();
    }
  }

  Future<void> _load(String key, Future<Quote> Function() loader) async {
    try {
      _results[key] = QuoteResult(quote: await loader());
    } catch (e) {
      // Si falla una actualización se conserva el último precio conocido.
      _results[key] = QuoteResult(quote: _results[key]?.quote, error: '$e');
    }
  }

  Future<void> _loadFx() async {
    try {
      _fxToday = await PriceService.instance.fxToday();
      _fxError = null;
    } catch (e) {
      _fxError = '$e';
    }
  }

  /// Se llama al cerrar sesión.
  void clear() {
    stopAutoRefresh();
    _results.clear();
    _watched = const [];
    _signature = '';
    _fxToday = null;
    _fxError = null;
    _lastUpdate = null;
    _refreshing = false;
    _reference = null;
    _refreshAgain = false;
    PriceService.instance.reset();
  }
}
