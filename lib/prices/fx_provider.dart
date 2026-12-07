import '../core/formatters.dart';
import 'http_json.dart';

/// Dólar oficial (Banco Nación), usando la cotización de VENTA.
///
/// - Hoy: dolarapi.com.
/// - Un día pasado: ArgentinaDatos (historial).
class FxProvider {
  Future<double> officialToday() async {
    final data = await fetchJson(Uri.https('dolarapi.com', '/v1/dolares/oficial'));
    final venta = data is Map ? numFrom(data['venta']) : null;
    if (venta == null || venta <= 0) {
      throw const FetchFailure('dolarapi.com no devolvió el dólar oficial');
    }
    return venta;
  }

  /// Dólar oficial de [date]. Si ese día no hubo cotización (fin de semana,
  /// feriado), usa la del día hábil anterior.
  Future<double> officialOn(DateTime date) async {
    final target = dateOnly(date);

    // 1) Consulta día por día, retrocediendo hasta una semana.
    var day = target;
    for (var i = 0; i < 7; i++) {
      try {
        final data = await fetchJson(
          Uri.https(
            'api.argentinadatos.com',
            '/v1/cotizaciones/dolares/oficial/'
            '${day.year}/${_two(day.month)}/${_two(day.day)}',
          ),
        );
        final venta = data is Map ? numFrom(data['venta']) : null;
        if (venta != null && venta > 0) return venta;
      } on FetchFailure catch (e) {
        if (e.statusCode != 404) rethrow;
      }
      day = DateTime(day.year, day.month, day.day - 1);
    }

    // 2) Respaldo: bajar el historial completo y buscar la fecha.
    final all = await fetchJson(
      Uri.https('api.argentinadatos.com', '/v1/cotizaciones/dolares/oficial'),
    );
    if (all is List) {
      double? found;
      for (final row in all) {
        if (row is! Map) continue;
        final d = DateTime.tryParse('${row['fecha']}');
        final venta = numFrom(row['venta']);
        if (d == null || venta == null || venta <= 0) continue;
        if (!dateOnly(d).isAfter(target)) found = venta;
      }
      if (found != null) return found;
    }

    throw FetchFailure(
      'No encontramos el dólar oficial del ${formatDate(date)}',
    );
  }

  String _two(int n) => n.toString().padLeft(2, '0');
}
