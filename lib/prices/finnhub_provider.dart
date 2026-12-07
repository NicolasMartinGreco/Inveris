import '../core/api_keys.dart';
import 'http_json.dart';
import 'quote.dart';

/// Precio actual de acciones de EE.UU. con la clave gratuita de Finnhub.
class FinnhubProvider {
  static bool get hasKey =>
      kFinnhubApiKey.trim().isNotEmpty && !kFinnhubApiKey.startsWith('PEGA');

  Future<Quote> quote(String symbol) async {
    if (!hasKey) throw const FetchFailure('Falta la clave de Finnhub.');

    final data = await fetchJson(
      Uri.https('finnhub.io', '/api/v1/quote', {
        'symbol': symbol,
        'token': kFinnhubApiKey.trim(),
      }),
    );
    if (data is! Map) {
      throw const FetchFailure('Finnhub devolvió un formato inesperado');
    }

    // c = precio actual, pc = cierre anterior, t = momento (segundos).
    final price = numFrom(data['c']);
    if (price == null || price <= 0) {
      throw FetchFailure('Finnhub no tiene precio para $symbol');
    }
    final prev = numFrom(data['pc']);
    final t = numFrom(data['t']);

    return Quote(
      price: price,
      previousClose: (prev != null && prev > 0) ? prev : null,
      time: (t != null && t > 0)
          ? DateTime.fromMillisecondsSinceEpoch((t * 1000).round())
          : null,
      source: 'Finnhub',
    );
  }
}
