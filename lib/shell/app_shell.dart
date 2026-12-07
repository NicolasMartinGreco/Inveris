import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../auth/auth_service.dart';
import '../core/app_config.dart';
import '../core/theme_controller.dart';
import '../data/investment_repository.dart';
import '../prices/comparison_store.dart';
import '../prices/price_store.dart';
import '../screens/home_screen.dart';
import '../screens/sales_screen.dart';

/// Estructura principal con el menú hamburguesa (arriba a la izquierda):
/// Home, Ventas y Cerrar sesión.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const List<String> _titles = ['Home', 'Ventas'];

  @override
  void initState() {
    super.initState();
    // Primer ingreso de la cuenta: crea Bull Market, IOL y Cocos.
    InvestmentRepository.instance.ensureDefaultBrokers();
    // Configuración de la comparación con la acción de referencia.
    ComparisonStore.instance.start();
  }

  @override
  void dispose() {
    // Al cerrar sesión no queda ningún precio ni dato de la cuenta en memoria.
    PriceStore.instance.clear();
    ComparisonStore.instance.clear();
    super.dispose();
  }

  void _select(int index) {
    Navigator.of(context).pop(); // Cierra el menú.
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final email = FirebaseAuth.instance.currentUser?.email ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_index]),
        actions: [
          IconButton(
            tooltip: isDark ? 'Modo claro' : 'Modo oscuro',
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: () => themeController
                .setMode(isDark ? ThemeMode.light : ThemeMode.dark),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              DrawerHeader(
                margin: EdgeInsets.zero,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                ),
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kAppName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onPrimaryContainer,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: const Text('Home'),
                selected: _index == 0,
                onTap: () => _select(0),
              ),
              ListTile(
                leading: const Icon(Icons.receipt_long_outlined),
                title: const Text('Ventas'),
                selected: _index == 1,
                onTap: () => _select(1),
              ),
              const Spacer(),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Cerrar sesión'),
                onTap: () => AuthService.instance.signOut(),
              ),
            ],
          ),
        ),
      ),
      body: _index == 0 ? const HomeScreen() : const SalesScreen(),
    );
  }
}
