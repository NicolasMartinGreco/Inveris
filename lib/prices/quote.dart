/// Precio actual de un activo y cierre del día anterior.
class Quote {
  const Quote({
    required this.price,
    this.previousClose,
    this.time,
    required this.source,
  });

  /// Último precio, en la moneda del mercado.
  final double price;

  /// Cierre de la rueda anterior (sirve para el cambio diario).
  final double? previousClose;

  /// Momento del precio, si la fuente lo informa.
  final DateTime? time;

  /// Nombre de la fuente (Finnhub, Yahoo, BYMA).
  final String source;
}
