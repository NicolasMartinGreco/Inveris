import 'package:flutter/material.dart';

/// Cartel "Registre su inversión".
///
/// Está siempre en el Home. Cuando no hay inversiones se muestra grande y
/// en el centro ([prominent] = true); cuando ya hay, queda compacto.
class RegisterInvestmentBanner extends StatelessWidget {
  const RegisterInvestmentBanner({
    super.key,
    required this.onTap,
    this.prominent = false,
  });

  final VoidCallback onTap;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (prominent) {
      return Card(
        color: scheme.primaryContainer,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_chart,
                  size: 64,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(height: 16),
                Text(
                  'Registre su inversión',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tocá acá para cargar tu primera compra de acciones.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        leading: Icon(Icons.add_chart, color: scheme.primary),
        title: const Text('Registre su inversión'),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
