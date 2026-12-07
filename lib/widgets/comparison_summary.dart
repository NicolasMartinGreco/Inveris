import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/purchase.dart';
import '../models/sale.dart';
import '../prices/comparison_store.dart';
import '../prices/price_store.dart';

/// "Tu NVDA +50 %", "AMD +100 %" y la diferencia en puntos.
class ComparisonSummary extends StatelessWidget {
  const ComparisonSummary({
    super.key,
    required this.myLabel,
    required this.myPct,
    required this.refTicker,
    required this.refPct,
    this.currencyNote = false,
  });

  final String myLabel;
  final double myPct;
  final String refTicker;
  final double refPct;

  /// Avisa que los porcentajes están en monedas distintas (pesos vs dólares).
  final bool currencyNote;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final diff = myPct - refPct;

    final String verdict;
    final Color verdictColor;
    if (diff.abs() < 0.005) {
      verdict = 'Mismo rendimiento que $refTicker';
      verdictColor = scheme.onSurfaceVariant;
    } else if (diff > 0) {
      verdict = 'Rendiste ${formatPoints(diff)} más que $refTicker';
      verdictColor = MarketColors.gain;
    } else {
      verdict = '$refTicker rindió ${formatPoints(diff)} más';
      verdictColor = MarketColors.loss;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PctRow(label: myLabel, pct: myPct),
        _PctRow(label: '$refTicker en el mismo período', pct: refPct),
        const Divider(height: 16),
        Text(
          verdict,
          style: textTheme.titleSmall?.copyWith(
            color: verdictColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        if (currencyNote) ...[
          const SizedBox(height: 4),
          Text(
            'Cada porcentaje está en la moneda de su activo (pesos contra '
            'dólares).',
            style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

class _PctRow extends StatelessWidget {
  const _PctRow({required this.label, required this.pct});

  final String label;
  final double pct;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = pct < 0 ? MarketColors.loss : MarketColors.gain;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: scheme.onSurfaceVariant)),
          ),
          Text(
            formatPct(pct),
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

/// Comparación de UNA compra con la acción de referencia. No muestra nada si
/// la comparación está apagada. Se actualiza sola con los precios.
class ComparisonBlock extends StatelessWidget {
  const ComparisonBlock({
    super.key,
    required this.purchase,
    this.showTitle = true,
    this.topPadding = 0,
  });

  final Purchase purchase;
  final bool showTitle;
  final double topPadding;

  @override
  Widget build(BuildContext context) {
    final store = ComparisonStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final mutedSmall =
        textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return ListenableBuilder(
      listenable: Listenable.merge([store, PriceStore.instance]),
      builder: (context, _) {
        final r = store.resultFor(purchase);
        final ref = r.refTicker ?? '';

        Widget wrap(Widget child) => Padding(
              padding: EdgeInsets.only(top: topPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showTitle) ...[
                    Text(
                      'Comparación con $ref',
                      style: textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                  ],
                  child,
                ],
              ),
            );

        switch (r.status) {
          case ComparisonStatus.off:
            return const SizedBox.shrink();

          case ComparisonStatus.sameStock:
            return wrap(
              Text(
                '${purchase.ticker} es tu acción de referencia: no hay nada '
                'que comparar.',
                style: mutedSmall,
              ),
            );

          case ComparisonStatus.sameDay:
            return wrap(
              Text(
                'Compraste hoy: la comparación con $ref arranca mañana, '
                'cuando haya un cierre contra el cual medir.',
                style: mutedSmall,
              ),
            );

          case ComparisonStatus.loading:
            return wrap(
              Row(
                children: [
                  const SizedBox(
                    height: 14,
                    width: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Calculando la comparación con $ref…',
                      style: mutedSmall,
                    ),
                  ),
                ],
              ),
            );

          case ComparisonStatus.error:
            return wrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No pudimos calcular la comparación con $ref.',
                    style: TextStyle(color: scheme.error),
                  ),
                  if (r.error != null) Text(r.error!, style: mutedSmall),
                  TextButton(
                    onPressed: () => store.retry(purchase),
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            );

          case ComparisonStatus.ready:
            return wrap(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ComparisonSummary(
                    myLabel: 'Tu ${purchase.ticker}',
                    myPct: r.myPct!,
                    refTicker: ref,
                    refPct: r.refPct!,
                    currencyNote: purchase.currency != 'USD',
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Se mide desde el cierre de $ref del '
                    '${formatDate(purchase.purchaseDate)}. Sin comisiones.',
                    style: mutedSmall,
                  ),
                ],
              ),
            );
        }
      },
    );
  }
}


/// Comparación VIVA de una venta con la acción de referencia elegida hoy.
/// Si cambiás la referencia, se recalcula sola.
class SaleComparisonBlock extends StatelessWidget {
  const SaleComparisonBlock({super.key, required this.sale});

  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final store = ComparisonStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final muted = textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return ListenableBuilder(
      listenable: Listenable.merge([store, PriceStore.instance]),
      builder: (context, _) {
        final r = store.resultForSale(sale);
        final ref = r.refTicker ?? '';

        switch (r.status) {
          case ComparisonStatus.off:
            return Text(
              'Sin comparación: elegí y activá una acción de referencia en '
              'el Home.',
              style: muted,
            );

          case ComparisonStatus.sameStock:
            return Text(
              '${sale.ticker} es tu acción de referencia: no hay nada que '
              'comparar.',
              style: muted,
            );

          case ComparisonStatus.sameDay:
            return Text(
              'Compra y venta el mismo día: no hay un período para comparar '
              'con $ref.',
              style: muted,
            );

          case ComparisonStatus.loading:
            return Row(
              children: [
                const SizedBox(
                  height: 14,
                  width: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Calculando la comparación con $ref…', style: muted),
                ),
              ],
            );

          case ComparisonStatus.error:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No pudimos calcular la comparación con $ref.',
                  style: TextStyle(color: scheme.error),
                ),
                if (r.error != null) Text(r.error!, style: muted),
                TextButton(
                  onPressed: () => store.retrySale(sale),
                  child: const Text('Reintentar'),
                ),
              ],
            );

          case ComparisonStatus.ready:
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ComparisonSummary(
                  myLabel: 'Tu venta de ${sale.ticker}',
                  myPct: r.myPct!,
                  refTicker: ref,
                  refPct: r.refPct!,
                  currencyNote: sale.currency != 'USD',
                ),
                const SizedBox(height: 4),
                Text(
                  'Con $ref como referencia actual: cierres del '
                  '${formatDate(sale.buyDate)} y del ${formatDate(sale.saleDate)}. '
                  'Sin comisiones.',
                  style: muted,
                ),
              ],
            );
        }
      },
    );
  }
}
