import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../shell/app_shell.dart';
import 'login_screen.dart';

/// Decide qué mostrar según haya o no una sesión iniciada.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == null) {
          return const LoginScreen();
        }
        return const AppShell();
      },
    );
  }
}
