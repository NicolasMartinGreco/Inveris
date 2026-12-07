import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Ingreso con huella o reconocimiento facial (lo que tenga el celular).
///
/// Como al cerrar sesión se vuelve al login, el ingreso biométrico funciona
/// así: si el usuario lo activa, el correo y la contraseña se guardan
/// cifrados en el almacén seguro de Android (Keystore) y solo se leen
/// después de que el sistema confirma la huella o el rostro.
class BiometricService {
  BiometricService._();

  static final BiometricService instance = BiometricService._();

  final LocalAuthentication _localAuth = LocalAuthentication();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  static const String _kEmail = 'bio_email';
  static const String _kPassword = 'bio_password';

  /// El celular tiene biometría y hay al menos una huella o rostro cargado.
  Future<bool> isAvailable() async {
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final enrolled = await _localAuth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> hasSavedCredentials() async {
    try {
      return (await _storage.read(key: _kEmail)) != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveCredentials(String email, String password) async {
    await _storage.write(key: _kEmail, value: email);
    await _storage.write(key: _kPassword, value: password);
  }

  Future<void> clearCredentials() async {
    await _storage.delete(key: _kEmail);
    await _storage.delete(key: _kPassword);
  }

  /// Pide la huella o el rostro y, si se confirma, devuelve las
  /// credenciales guardadas. Devuelve null si se cancela o falla.
  Future<({String email, String password})?> unlockCredentials() async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'Confirmá tu identidad para ingresar',
        biometricOnly: true,
      );
      if (!ok) return null;

      final email = await _storage.read(key: _kEmail);
      final password = await _storage.read(key: _kPassword);
      if (email == null || password == null) return null;
      return (email: email, password: password);
    } catch (_) {
      return null;
    }
  }
}
