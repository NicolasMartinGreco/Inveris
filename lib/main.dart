import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';


import 'auth/auth_gate.dart';
import 'core/app_config.dart';
import 'core/app_keys.dart';
import 'core/inactivity_watcher.dart';
import 'core/theme.dart';
import 'core/theme_controller.dart';
import 'firebase_options.dart'; // Lo genera `flutterfire configure`.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Formato de fechas y números en español de Argentina.
  Intl.defaultLocale = 'es_AR';
  await initializeDateFormatting('es_AR');

  // Seguridad: Firebase recuerda la sesión entre aperturas. Para que nadie
  // que tome el celular entre directo, cada vez que la app se abre desde
  // cero se vuelve a pedir identificarse.
  await FirebaseAuth.instance.signOut();

  await themeController.load();
  runApp(const InversionesApp());
}

class InversionesApp extends StatelessWidget {
  const InversionesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: themeController,
      builder: (context, _) => MaterialApp(
        title: kAppName,
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeController.mode,
        locale: const Locale('es', 'AR'),
        supportedLocales: const [Locale('es', 'AR'), Locale('es')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) =>
            InactivityWatcher(child: child ?? const SizedBox.shrink()),
        home: const AuthGate(),
      ),
    );
  }
}
