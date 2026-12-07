import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import 'app_config.dart';

/// Cierra la sesión cuando el usuario no toca la pantalla durante
/// [kInactivityTimeout], y también si la app estuvo en segundo plano
/// ese mismo tiempo (los timers pueden pausarse con la app en background).
///
/// Envuelve a toda la app desde `MaterialApp.builder`, así que cualquier
/// toque en cualquier pantalla reinicia el contador.
class InactivityWatcher extends StatefulWidget {
  const InactivityWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<InactivityWatcher> createState() => _InactivityWatcherState();
}

class _InactivityWatcherState extends State<InactivityWatcher>
    with WidgetsBindingObserver {
  Timer? _timer;
  DateTime? _pausedAt;
  StreamSubscription<User?>? _authSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user == null) {
        _timer?.cancel();
      } else {
        _restart();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _restart() {
    _timer?.cancel();
    if (FirebaseAuth.instance.currentUser == null) return;
    _timer = Timer(kInactivityTimeout, _expire);
  }

  void _expire() {
    if (FirebaseAuth.instance.currentUser == null) return;
    AuthService.instance.signOut(
      reason:
          'Cerramos tu sesión por inactividad (${kInactivityTimeout.inMinutes} minutos). Volvé a ingresar.',
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt) >= kInactivityTimeout) {
        _expire();
      } else {
        _restart();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _restart(),
      onPointerMove: (_) => _restart(),
      onPointerUp: (_) => _restart(),
      child: widget.child,
    );
  }
}
