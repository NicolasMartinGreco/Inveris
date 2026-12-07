import 'package:flutter/material.dart';

/// Llave global del Navigator. Se usa para volver a la raíz (cerrando
/// diálogos y pantallas abiertas) cuando se cierra la sesión.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
