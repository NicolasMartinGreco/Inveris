import '../models/enums.dart';
import 'http_json.dart';
import 'quote.dart';

/// Acciones y CEDEARs argentinos, desde la API pública de BYMA Data.
///
/// Es un servicio público pero NO oficial/documentado: los datos tienen
/// unos 20 minutos de demora y el formato puede cambiar sin aviso.
class BymaProvider {
  static const String _host = 'open.bymadata.com.ar';
  static const String _prefix = '/vanoms-be-core/rest/api/bymadata/free';

  static const Map<String, Object> _body = {
    'excludeZeroPxAndQty': true,
    'T2': true,
    'T1': false,
    'T0': false,
  };

  static const Duration _ttl = Duration(seconds: 45);

  /// Cada panel (CEDEARs, líderes, general) se baja entero y se reutiliza
  /// unos segundos para no repetir la consulta por cada papel.
  final Map<String, _Board> _boards = {};

  Future<Quote> quote(String ticker, AssetType type) async {
    final symbol = ticker.trim().toUpperCase();
    final endpoints = type == AssetType.cedear
        ? const ['cedears']
        : const ['leading-equity', 'general-equity'];

    FetchFailure? lastError;
    for (final endpoint in endpoints) {
      try {
        final board = await _board(endpoint);
        final q = board.quotes[symbol];
        if (q != null) return q;
      } on FetchFailure catch (e) {
        lastError = e;
      }
    }
    if (lastError != null) throw lastError;
    throw FetchFailure('BYMA no tiene precio para $symbol');
  }

  Future<_Board> _board(String endpoint) async {
    final cached = _boards[endpoint];
    if (cached != null && DateTime.now().difference(cached.at) < _ttl) {
      return cached;
    }

    final data = await fetchJson(
      Uri.https(_host, '$_prefix/$endpoint'),
      jsonBody: _body,
    );
    final rows = data is Map ? data['data'] : data;
    if (rows is! List) {
      throw const FetchFailure('BYMA devolvió un formato distinto al esperado');
    }

    final quotes = <String, Quote>{};
    final ranks = <String, double>{};
    for (final row in rows) {
      if (row is! Map) continue;
      final symbol = (row['symbol'] ?? row['ticker'])?.toString().trim().toUpperCase();
      if (symbol == null || symbol.isEmpty) continue;

      final prev = _first(row, const ['previousClosingPrice', 'previousClose']);
      final price = _first(row, const [
            'trade',
            'last',
            'price',
            'closingPrice',
            'settlementPrice',
          ]) ??
          prev;
      if (price == null) continue;

      // Cada papel viene una vez por plazo de liquidación: "1" contado
      // inmediato, "2" 24 hs, "3" 48 hs. Se prefiere 24 hs (el habitual) y,
      // si no hay, el plazo con más volumen.
      final volume = numFrom(row['volume']) ?? 0;
      final rank = (row['settlementType']?.toString() == '2' ? 1e15 : 0.0) + volume;
      if (rank <= (ranks[symbol] ?? -1)) continue;
      ranks[symbol] = rank;

      quotes[symbol] = Quote(price: price, previousClose: prev, source: 'BYMA');
    }

    final board = _Board(DateTime.now(), quotes);
    _boards[endpoint] = board;
    return board;
  }

  /// Primer campo con un número mayor a 0.
  double? _first(Map row, List<String> keys) {
    for (final k in keys) {
      final v = numFrom(row[k]);
      if (v != null && v > 0) return v;
    }
    return null;
  }
}

class _Board {
  _Board(this.at, this.quotes);

  final DateTime at;
  final Map<String, Quote> quotes;
}