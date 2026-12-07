import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/app_config.dart';
import 'auth_service.dart';
import 'biometric_service.dart';

/// Pantalla de ingreso: correo y contraseña, crear cuenta, recuperar
/// contraseña e ingreso con huella o rostro.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _isRegister = false;
  bool _obscure = true;
  bool _loading = false;
  String? _error;
  String? _info;

  bool _bioAvailable = false;
  bool _bioSaved = false;
  bool _enableBio = false;

  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    // Si venimos de un cierre automático, mostramos el motivo una sola vez.
    _info = AuthService.instance.logoutReason.value;
    AuthService.instance.logoutReason.value = null;
    _loadBiometricState();
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBiometricState() async {
    final available = await BiometricService.instance.isAvailable();
    final saved =
        available && await BiometricService.instance.hasSavedCredentials();
    if (!mounted) return;
    setState(() {
      _bioAvailable = available;
      _bioSaved = saved;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    final enableBio = _enableBio && _bioAvailable;
    final isRegister = _isRegister;

    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      if (isRegister) {
        await AuthService.instance.register(email, pass);
      } else {
        await AuthService.instance.signIn(email, pass);
      }
      if (enableBio) {
        await BiometricService.instance.saveCredentials(email, pass);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = AuthService.messageFor(e));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Ocurrió un error inesperado. Probá de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _biometricLogin() async {
    setState(() {
      _loading = true;
      _error = null;
      _info = null;
    });

    try {
      final creds = await BiometricService.instance.unlockCredentials();
      if (creds == null) return; // Cancelado o sin datos guardados.
      await AuthService.instance.signIn(creds.email, creds.password);
    } on FirebaseAuthException catch (e) {
      const invalid = {
        'invalid-credential',
        'wrong-password',
        'user-not-found',
        'user-disabled',
      };
      if (invalid.contains(e.code)) {
        await BiometricService.instance.clearCredentials();
        await _loadBiometricState();
        if (mounted) {
          setState(() => _error =
              'Tus datos guardados ya no son válidos. Ingresá con tu contraseña.');
        }
      } else if (mounted) {
        setState(() => _error = AuthService.messageFor(e));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Ocurrió un error inesperado. Probá de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    final ctrl = TextEditingController(text: _emailCtrl.text.trim());
    final email = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recuperar contraseña'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Te enviamos un correo con un enlace para crear una contraseña nueva.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: ctrl,
              autofocus: true,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Enviar'),
          ),
        ],
      ),
    );

    if (email == null || email.isEmpty) return;

    try {
      await AuthService.instance.sendPasswordReset(email);
      if (!mounted) return;
      setState(() {
        _error = null;
        _info =
            'Si el correo está registrado, te enviamos el enlace para recuperar tu contraseña.';
      });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = AuthService.messageFor(e));
    }
  }

  Future<void> _forgetBiometric() async {
    await BiometricService.instance.clearCredentials();
    await _loadBiometricState();
    if (mounted) {
      setState(() => _info = 'Listo, ya no se guarda tu ingreso con huella.');
    }
  }

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      border: const OutlineInputBorder(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(
                          Icons.show_chart,
                          size: 40,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      kAppName,
                      textAlign: TextAlign.center,
                      style: textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _isRegister
                          ? 'Creá tu cuenta'
                          : 'Ingresá para ver tus inversiones',
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 24),
                    if (_info != null) ...[
                      _MessageBox(
                        text: _info!,
                        icon: Icons.info_outline,
                        background: scheme.secondaryContainer,
                        foreground: scheme.onSecondaryContainer,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (_error != null) ...[
                      _MessageBox(
                        text: _error!,
                        icon: Icons.error_outline,
                        background: scheme.errorContainer,
                        foreground: scheme.onErrorContainer,
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration:
                          _decoration('Correo electrónico', Icons.email_outlined),
                      validator: (v) {
                        final value = (v ?? '').trim();
                        if (value.isEmpty) return 'Ingresá tu correo.';
                        if (!_emailRegex.hasMatch(value)) {
                          return 'El correo no es válido.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _passCtrl,
                      obscureText: _obscure,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: _isRegister
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_isRegister && !_loading) _submit();
                      },
                      decoration: _decoration(
                        'Contraseña',
                        Icons.lock_outline,
                        suffix: IconButton(
                          tooltip: _obscure ? 'Mostrar' : 'Ocultar',
                          icon: Icon(_obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      validator: (v) {
                        final value = v ?? '';
                        if (value.isEmpty) return 'Ingresá tu contraseña.';
                        if (_isRegister && value.length < 8) {
                          return 'Usá al menos 8 caracteres.';
                        }
                        return null;
                      },
                    ),
                    if (_isRegister) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _confirmCtrl,
                        obscureText: _obscure,
                        textInputAction: TextInputAction.done,
                        decoration: _decoration(
                          'Repetir contraseña',
                          Icons.lock_reset_outlined,
                        ),
                        validator: (v) => v != _passCtrl.text
                            ? 'Las contraseñas no coinciden.'
                            : null,
                      ),
                    ],
                    if (!_isRegister)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _loading ? null : _forgotPassword,
                          child: const Text('¿Olvidaste tu contraseña?'),
                        ),
                      ),
                    if (_bioAvailable && !_bioSaved)
                      CheckboxListTile(
                        value: _enableBio,
                        onChanged: _loading
                            ? null
                            : (v) => setState(() => _enableBio = v ?? false),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                            'Activar ingreso con huella en este celular'),
                      ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _loading ? null : _submit,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _loading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_isRegister ? 'Crear cuenta' : 'Ingresar'),
                    ),
                    if (!_isRegister && _bioSaved) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _loading ? null : _biometricLogin,
                        icon: const Icon(Icons.fingerprint),
                        label: const Text('Ingresar con huella'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                      TextButton(
                        onPressed: _loading ? null : _forgetBiometric,
                        child: const Text('Dejar de usar huella en este celular'),
                      ),
                    ],
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _loading
                          ? null
                          : () => setState(() {
                                _isRegister = !_isRegister;
                                _error = null;
                                _info = null;
                                _confirmCtrl.clear();
                              }),
                      child: Text(
                        _isRegister
                            ? '¿Ya tenés cuenta? Ingresá'
                            : '¿No tenés cuenta? Creá una',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({
    required this.text,
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final String text;
  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: TextStyle(color: foreground)),
          ),
        ],
      ),
    );
  }
}
