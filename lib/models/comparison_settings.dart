/// Configuración de la comparación: una sola acción de referencia para toda
/// la app, con un check para activarla. Se guarda en Firestore:
/// users/{uid}/settings/comparison
class ComparisonSettings {
  const ComparisonSettings({
    this.enabled = false,
    this.selected,
    this.tickers = const [],
  });

  /// El check del Home.
  final bool enabled;

  /// Acción de referencia elegida (ej.: AMD).
  final String? selected;

  /// Lista de acciones de referencia que el usuario fue agregando.
  final List<String> tickers;

  /// Comparación en uso: activada Y con una acción elegida. Si está
  /// activada tiene que haber siempre una acción puesta.
  bool get active => enabled && selected != null;

  ComparisonSettings copyWith({
    bool? enabled,
    String? selected,
    bool clearSelected = false,
    List<String>? tickers,
  }) {
    final newSelected = clearSelected ? null : (selected ?? this.selected);
    return ComparisonSettings(
      enabled: (enabled ?? this.enabled) && newSelected != null,
      selected: newSelected,
      tickers: tickers ?? this.tickers,
    );
  }

  factory ComparisonSettings.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const ComparisonSettings();
    final selected = map['selected'] as String?;
    final raw = map['tickers'];
    return ComparisonSettings(
      enabled: map['enabled'] == true && selected != null,
      selected: selected,
      tickers: raw is List ? raw.map((e) => e.toString()).toList() : <String>[],
    );
  }

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'selected': selected,
        'tickers': tickers,
      };
}
