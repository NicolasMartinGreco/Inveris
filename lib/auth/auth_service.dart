import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/app_keys.dart';

/// Acceso a Firebase Auth (correo y contraseña) en un solo lugar.
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// Mensaje que la pantalla de login muestra una vez después de un cierre
  /// de sesión automático (por ejemplo, por inactividad).
  final ValueNotifier<String?> logoutReason = ValueNotifier<String?>(null);

  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> register(String email, String password) async {
    await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> sendPasswordReset(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Cierra la sesión y vuelve a la raíz de la navegación para que no
  /// quede ninguna pantalla ni diálogo abierto con datos a la vista.
  Future<void> signOut({String? reason}) async {
    logoutReason.value = reason;
    navigatorKey.currentState?.popUntil((route) => route.isFirst);
    await _auth.signOut();
  }

  /// Traduce los códigos de error de Firebase a mensajes en español.
  static String messageFor(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'El correo electrónico no es válido.';
      case 'user-disabled':
        return 'Esta cuenta fue deshabilitada.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Correo o contraseña incorrectos.';
      case 'email-already-in-use':
        return 'Ya existe una cuenta con ese correo.';
      case 'weak-password':
        return 'La contraseña es muy débil. Usá al menos 8 caracteres.';
      case 'network-request-failed':
        return 'No hay conexión a internet. Revisá tu red e intentá de nuevo.';
      case 'too-many-requests':
        return 'Demasiados intentos. Esperá unos minutos e intentá de nuevo.';
      case 'operation-not-allowed':
        return 'El ingreso con correo y contraseña no está habilitado en Firebase.';
      default:
        return 'No pudimos completar la operación (${e.code}).';
    }
  }
}
