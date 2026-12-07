import '../core/formatters.dart';
import 'http_json.dart';
import 'quote.dart';

/// Yahoo Finance (servicio NO oficial): sirve para el precio histórico y
/// como respaldo del precio actual de EE.UU.
class YahooProvider {
  static const String _host = 'query1.finance.yahoo.com';

  Future<Map<String, dynamic>> _chart(
    String symbol,
    Map<String, String> params,
  ) async {
    final data = await fetchJson(
      Uri.https(_host, '/v8/finance/chart/$symbol', params),
    );
    final results = (data is Map ? data['chart'] : null) is Map
        ? (data['chart'] as Map)['result']
        : null;
    if (results is! List || results.isEmpty || results.first is! Map) {
      throw FetchFailure('Yahoo no encontró $symbol');
    }
    return Map<String, dynamic>.from(results.first as Map);
  }

  /// Cierres diarios no nulos: lista de (fecha UTC, cierre).
  List<({DateTime date, double close})> _closes(Map<String, dynamic> result) {
    final stamps = result['timestamp'];
    final indicators = result['indicators'];
    final quoteList = indicators is Map ? indicators['quote'] : null;
    final closes = (quoteList is List && quoteList.isNotEmpty && quoteList.first is Map)
        ? (quoteList.first as Map)['close']
        : null;
    if (stamps is! List || closes is! List) return const [];

    final out = <({DateTime date, double close})>[];
    for (var i = 0; i < stamps.length && i < closes.length; i++) {
      final ts = numFrom(stamps[i]);
      final close = numFrom(closes[i]);
      if (ts == null || close == null || close <= 0) continue;
      final dt = DateTime.fromMillisecondsSinceEpoch(
        (ts * 1000).round(),
        isUtc: true,
      );
      out.add((date: DateTime.utc(dt.year, dt.month, dt.day), close: close));
    }
    return out;
  }

  /// Precio actual y cierre anterior (respaldo de Finnhub).
  Future<Quote> quote(String symbol) async {
    final result = await _chart(symbol, {'range': '5d', 'interval': '1d'});
    final meta = result['meta'];
    final price = meta is Map ? numFrom(meta['regularMarketPrice']) : null;
    if (price == null || price <= 0) {
      throw FetchFailure('Yahoo no tiene precio para $symbol');
    }

    final closes = _closes(result);
    // El último cierre es el de hoy (o el de la última rueda); el anterior
    // es el que sirve de referencia para el cambio diario.
    final prev = closes.length >= 2 ? closes[closes.length - 2].close : null;

    return Quote(price: price, previousClose: prev, source: 'Yahoo');
  }

  /// Cierre de la rueda de [date]. Si ese día no hubo rueda (fin de semana,
  /// feriado), devuelve el cierre de la última rueda anterior.
  Future<double> closeOn(String symbol, DateTime date) async {
    final target = DateTime.utc(date.year, date.month, date.day);
    final from = target.subtract(const Duration(days: 7));
    final to = target.add(const Duration(days: 3));

    final result = await _chart(symbol, {
      'period1': '${from.millisecondsSinceEpoch ~/ 1000}',
      'period2': '${to.millisecondsSinceEpoch ~/ 1000}',
      'interval': '1d',
    });

    double? found;
    for (final c in _closes(result)) {
      if (!c.date.isAfter(target)) found = c.close;
    }
    if (found == null) {
      throw FetchFailure(
        'Yahoo no tiene el cierre de $symbol del ${formatDate(date)}',
      );
    }
    return found;
  }
}
