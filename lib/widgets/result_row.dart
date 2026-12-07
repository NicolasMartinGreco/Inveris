import 'package:flutter/material.dart';

import 'result_text.dart';

/// Fila "etiqueta ........ ganancia/pérdida" (con color).
class ResultRow extends StatelessWidget {
  const ResultRow({
    super.key,
    required this.label,
    required this.amount,
    required this.pct,
    required this.currency,
  });

  final String label;
  final double? amount;
  final double? pct;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final a = amount;
    final p = pct;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: (a == null || p == null)
                  ? Text('—', style: TextStyle(color: scheme.onSurfaceVariant))
                  : ResultText(amount: a, pct: p, currency: currency),
            ),
          ),
        ],
      ),
    );
  }
}
