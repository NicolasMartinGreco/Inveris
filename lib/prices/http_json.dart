import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Error al consultar un servicio de precios. El mensaje está pensado para
/// mostrarse en pantalla.
class FetchFailure implements Exception {
  const FetchFailure(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

const String _userAgent =
    'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) '
    'Chrome/124.0 Mobile Safari/537.36';

/// GET (o POST si hay [jsonBody]) que devuelve el JSON ya decodificado.
Future<dynamic> fetchJson(
  Uri uri, {
  Map<String, String>? headers,
  Object? jsonBody,
}) async {
  final allHeaders = <String, String>{
    'User-Agent': _userAgent,
    'Accept': 'application/json',
    ...?headers,
  };

  try {
    final http.Response res;
    if (jsonBody == null) {
      res = await http
          .get(uri, headers: allHeaders)
          .timeout(const Duration(seconds: 12));
    } else {
      res = await http
          .post(
            uri,
            headers: {...allHeaders, 'Content-Type': 'application/json'},
            body: jsonEncode(jsonBody),
          )
          .timeout(const Duration(seconds: 12));
    }

    if (res.statusCode != 200) {
      throw FetchFailure(
        '${uri.host} respondió ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    return jsonDecode(utf8.decode(res.bodyBytes));
  } on TimeoutException {
    throw FetchFailure('${uri.host} no respondió a tiempo');
  } on http.ClientException {
    throw FetchFailure('No hay conexión con ${uri.host}');
  } on FormatException {
    throw FetchFailure('${uri.host} devolvió una respuesta inesperada');
  }
}

/// Convierte un valor del JSON (número o texto) en double.
double? numFrom(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim().replaceAll(',', '.'));
  return null;
}
