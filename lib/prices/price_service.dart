import '../core/formatters.dart';
import '../models/enums.dart';
import 'byma_provider.dart';
import 'finnhub_provider.dart';
import 'fx_provider.dart';
import 'history_cache.dart';
import 'quote.dart';
import 'yahoo_provider.dart';

/// Punto único de acceso a precios y dólar. Los proveedores se pueden
/// cambiar acá (por ejemplo por uno pago con tiempo real) sin tocar las
/// pantallas.
class PriceService {
  PriceService._();

  static final PriceService instance = PriceService._();

  final FinnhubProvider _finnhub = FinnhubProvider();
  final YahooProvider _yahoo = YahooProvider();
  final BymaProvider _byma = BymaProvider();
  final FxProvider _fx = FxProvider();
  final HistoryCache _cache = HistoryCache.instance;

  double? _fxToday;
  DateTime? _fxTodayAt;

  /// Precio actual según el mercado del activo.
  ///
  /// Si BYMA no informa precio (por ejemplo fines de semana y feriados, sin
  /// operaciones), se usa el último valor conocido que da Yahoo ("TICKER.BA").
  Future<Quote> quote(Market market, AssetType type, String ticker) async {
    if (market == Market.byma) {
      try {
        return await _byma.quote(ticker, type);
      } catch (e) {
        try {
          return await _yahoo.quote('${ticker.trim().toUpperCase()}.BA');
        } catch (_) {
          throw e; // Se informa el error original de BYMA.
        }
      }
    }
    return usQuote(ticker);
  }

  /// Acción de EE.UU.: Finnhub si hay clave y, si falla, Yahoo.
  Future<Quote> usQuote(String ticker) async {
    if (FinnhubProvider.hasKey) {
      try {
        return await _finnhub.quote(ticker);
      } catch (_) {
        // Se prueba con Yahoo.
      }
    }
    return _yahoo.quote(ticker);
  }

  /// Dólar oficial de hoy (se reutiliza 5 minutos).
  Future<double> fxToday() async {
    final at = _fxTodayAt;
    final cached = _fxToday;
    if (cached != null &&
        at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 5)) {
      return cached;
    }
    final value = await _fx.officialToday();
    _fxToday = value;
    _fxTodayAt = DateTime.now();
    return value;
  }

  /// Dólar oficial de un día. Los días pasados se guardan para siempre.
  Future<double> fxOn(DateTime date) {
    if (_isTodayOrFuture(date)) return fxToday();
    return _cache.getOrFetch('FX_OFICIAL_${ymd(date)}', () => _fx.officialOn(date));
  }

  /// Cierre de una acción de EE.UU. en un día. Los días pasados se guardan.
  Future<double> usCloseOn(String ticker, DateTime date) {
    final symbol = ticker.trim().toUpperCase();
    if (_isTodayOrFuture(date)) {
      return usQuote(symbol).then((q) => q.price);
    }
    return _cache.getOrFetch(
      '${symbol}_${ymd(date)}',
      () => _yahoo.closeOn(symbol, date),
    );
  }

  bool _isTodayOrFuture(DateTime date) =>
      !dateOnly(date).isBefore(dateOnly(DateTime.now()));

  /// Al cerrar sesión se limpia lo que quedó en memoria.
  void reset() {
    _fxToday = null;
    _fxTodayAt = null;
    _cache.clearMemory();
  }
}
