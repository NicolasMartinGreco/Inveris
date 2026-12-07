import 'http_json.dart';

/// Sugerencia del ratio de un CEDEAR (cuántos CEDEARs equivalen a 1 acción
/// original) a partir de un listado público.
///
/// El listado ([gndelia/cedears]) está archivado y su última actualización
/// es de 2024: sirve como sugerencia, siempre hay que poder corregirla.
class CedearRatios {
  CedearRatios._();

  static final CedearRatios instance = CedearRatios._();

  static final Uri _url =
      Uri.https('cedears.s3.us-east-2.amazonaws.com', '/cedears.json');

  Map<String, double>? _ratios;

  /// Ratio sugerido para [ticker], o null si no está o no se pudo consultar.
  Future<double?> suggest(String ticker) async {
    try {
      _ratios ??= await _load();
      return _ratios![ticker.trim().toUpperCase()];
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, double>> _load() async {
    final data = await fetchJson(_url);
    final out = <String, double>{};

    void add(String? ticker, Object? ratio) {
      final t = ticker?.trim().toUpperCase();
      final r = _parseRatio(ratio);
      if (t != null && t.isNotEmpty && r != null && r > 0) out[t] = r;
    }

    String? tickerOf(Map item) {
      for (final k in const ['ticker', 'symbol', 'cedear', 'simbolo']) {
        final v = item[k];
        if (v != null) return v.toString();
      }
      return null;
    }

    Object? ratioOf(Map item) => item['ratio'] ?? item['conversion'];

    if (data is List) {
      for (final item in data) {
        if (item is Map) add(tickerOf(item), ratioOf(item));
      }
    } else if (data is Map) {
      for (final entry in data.entries) {
        final value = entry.value;
        if (value is Map) {
          add(tickerOf(value) ?? entry.key.toString(), ratioOf(value));
        } else {
          add(entry.key.toString(), value);
        }
      }
    }
    return out;
  }

  /// Acepta 10, "10" o "10:1" (10 CEDEARs por cada acción). También "1:2",
  /// que equivale a 0,5.
  double? _parseRatio(Object? value) {
    if (value is String && value.contains(':')) {
      final parts = value.split(':');
      final left = numFrom(parts.first);
      final right = numFrom(parts.last);
      if (left == null || right == null || right == 0) return null;
      return left / right;
    }
    return numFrom(value);
  }
}
