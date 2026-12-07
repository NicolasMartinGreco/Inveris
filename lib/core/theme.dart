import 'package:flutter/material.dart';

/// Tema de la app: estilo "app financiera", con modo claro y oscuro.
class AppTheme {
  AppTheme._();

  // Verde financiero. Si más adelante querés otro color de marca,
  // se cambia solo acá.
  static const Color _seed = Color(0xFF00A86B);

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: _seed,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor:
          brightness == Brightness.dark ? const Color(0xFF0B1220) : null,
      appBarTheme: const AppBarTheme(centerTitle: false),
    );
  }
}

/// Colores semánticos para ganancias y pérdidas (se usan desde la Fase 3).
class MarketColors {
  MarketColors._();

  static const Color gain = Color(0xFF16A34A);
  static const Color loss = Color(0xFFDC2626);
}
