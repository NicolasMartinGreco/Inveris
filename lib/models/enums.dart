/// Mercado donde se compró el activo.
enum Market { byma, us }

/// Tipo de activo. Hoy: acciones y CEDEARs (escalable a otros más adelante).
enum AssetType { stock, cedear }

extension MarketX on Market {
  String get label => this == Market.byma ? 'BYMA' : 'EE.UU.';

  /// BYMA se opera en pesos; EE.UU. en dólares.
  String get currency => this == Market.byma ? 'ARS' : 'USD';
}

extension AssetTypeX on AssetType {
  String get label => this == AssetType.stock ? 'Acción' : 'CEDEAR';
}

/// Busca un valor del enum por su nombre; si no existe devuelve [fallback].
T enumByName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}
