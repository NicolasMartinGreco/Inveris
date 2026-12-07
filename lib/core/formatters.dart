import 'package:intl/intl.dart';

final DateFormat _dateFmt = DateFormat('dd/MM/yyyy');
final NumberFormat _moneyFmt = NumberFormat('#,##0.00', 'es_AR');
final NumberFormat _qtyFmt = NumberFormat('#,##0.######', 'es_AR');

String formatDate(DateTime d) => _dateFmt.format(d);

/// Solo la fecha, sin hora (medianoche local).
DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Fecha como `20251030` (clave para guardar valores históricos).
String ymd(DateTime d) =>
    '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';

String formatTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String currencySymbol(String currency) => currency == 'USD' ? 'US\$' : '\$';

/// Ej.: `$ 1.234,50` o `US$ 99,00`.
String formatMoney(double value, String currency) {
  final sign = value < 0 ? '-' : '';
  return '$sign${currencySymbol(currency)} ${_moneyFmt.format(value.abs())}';
}

/// Ej.: `+$ 1.234,50` o `-US$ 99,00` (para ganancias y pérdidas).
String formatSignedMoney(double value, String currency) {
  final sign = value > 0 ? '+' : (value < 0 ? '-' : '');
  return '$sign${currencySymbol(currency)} ${_moneyFmt.format(value.abs())}';
}

String formatQty(double value) => _qtyFmt.format(value);

/// Diferencia entre dos rendimientos, en puntos porcentuales. Ej.: `50,00 pts`.
String formatPoints(double value) => '${_moneyFmt.format(value.abs())} pts';

/// Ej.: `+12,50%`.
String formatPct(double value) {
  final sign = value > 0 ? '+' : (value < 0 ? '-' : '');
  return '$sign${_moneyFmt.format(value.abs())}%';
}

/// Número sin separador de miles y con punto decimal, para cargarlo en un
/// campo de texto editable (ej.: `1000` o `12.5`).
String plainNumber(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}

/// Acepta coma o punto como separador decimal. Devuelve null si no es válido.
double? parseNumber(String? text) {
  if (text == null) return null;
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}
