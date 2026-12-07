import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';

/// Ganancia o pérdida con color (verde / rojo) y flecha.
class ResultText extends StatelessWidget {
  const ResultText({
    super.key,
    required this.amount,
    required this.pct,
    required this.currency,
    this.large = false,
  });

  final double amount;
  final double pct;
  final String currency;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final isLoss = amount < 0;
    final color = isLoss ? MarketColors.loss : MarketColors.gain;
    final style = (large
            ? Theme.of(context).textTheme.titleLarge
            : Theme.of(context).textTheme.bodyLarge)
        ?.copyWith(color: color, fontWeight: FontWeight.bold);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isLoss ? Icons.arrow_drop_down : Icons.arrow_drop_up,
          color: color,
          size: large ? 32 : 24,
        ),
        Flexible(
          child: Text(
            '${formatSignedMoney(amount, currency)}  (${formatPct(pct)})',
            style: style,
          ),
        ),
      ],
    );
  }
}
