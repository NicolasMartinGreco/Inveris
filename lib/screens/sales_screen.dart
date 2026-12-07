import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../data/investment_repository.dart';
import '../models/enums.dart';
import '../models/sale.dart';
import '../prices/comparison_store.dart';
import '../widgets/comparison_summary.dart';
import '../widgets/result_row.dart';
import '../widgets/result_text.dart';
import '../widgets/tag_chip.dart';

/// Historial de ventas: resultado de cada venta respecto de la compra.
/// Incluye la comparación guardada contra la acción de referencia.
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  late final Stream<List<Sale>> _stream =
      InvestmentRepository.instance.watchSales();

  /// Grupos (por acción) desplegados.
  final Set<String> _expanded = {};

  void _toggle(String key) {
    setState(() {
      if (!_expanded.remove(key)) _expanded.add(key);
    });
  }

  /// Agrupa por acción; los grupos van ordenados por su venta más reciente
  /// y, dentro de cada uno, de la venta más nueva a la más vieja.
  List<List<Sale>> _group(List<Sale> sales) {
    final map = <String, List<Sale>>{};
    for (final s in sales) {
      map.putIfAbsent('${s.market.name}:${s.ticker}', () => []).add(s);
    }
    final groups = map.values.toList();
    for (final g in groups) {
      g.sort((a, b) => b.saleDate.compareTo(a.saleDate));
    }
    groups.sort((a, b) => b.first.saleDate.compareTo(a.first.saleDate));
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Sale>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No pudimos cargar tus ventas. Revisá tu conexión y volvé a '
                'entrar.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final sales = snapshot.data!;
        if (sales.isEmpty) return const _EmptyState();

        // Avisa qué ventas comparar (fuera del build).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ComparisonStore.instance.watchSales(sales);
        });

        final groups = _group(sales);

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: groups.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, i) {
            final g = groups[i];
            if (g.length == 1) return _SaleCard(sale: g.first);
            final key = '${g.first.market.name}:${g.first.ticker}';
            return _SaleGroupCard(
              sales: g,
              expanded: _expanded.contains(key),
              onToggle: () => _toggle(key),
            );
          },
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Todavía no registraste ventas',
              textAlign: TextAlign.center,
              style: textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'Para vender, entrá a una compra desde el Home y tocá '
              '"Registrar venta".',
              textAlign: TextAlign.center,
              style: textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _SaleCard extends StatelessWidget {
  const _SaleCard({required this.sale, this.inGroup = false});

  final Sale sale;

  /// Dentro de un grupo se dibuja con borde en vez de sombra.
  final bool inGroup;

  Future<void> _confirmDelete(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar esta venta?'),
        content: Text(
          'Se borra la venta de ${formatQty(sale.quantity)} ${sale.ticker} del '
          '${formatDate(sale.saleDate)}. Lo vendido vuelve a la compra '
          'original y reaparece en el Home. No se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await InvestmentRepository.instance.deleteSale(sale);
      messenger.showSnackBar(const SnackBar(content: Text('Venta borrada.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
        content: Text('No pudimos borrar la venta. Intentá de nuevo.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final s = sale;
    final mutedStyle =
        textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);

    return Card(
      margin: EdgeInsets.zero,
      elevation: inGroup ? 0 : null,
      shape: inGroup
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.outlineVariant),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  s.ticker,
                  style: textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                TagChip(s.market.label),
                const SizedBox(width: 4),
                TagChip(s.assetType.label),
                const Spacer(),
                Text(
                  formatDate(s.saleDate),
                  style: textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                IconButton(
                  tooltip: 'Borrar venta',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.delete_outline, color: scheme.error),
                  onPressed: () => _confirmDelete(context),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Vendiste ${formatQty(s.quantity)} · '
              'compra del ${formatDate(s.buyDate)}',
              style: mutedStyle,
            ),
            const SizedBox(height: 2),
            Text(
              '${formatMoney(s.buyPrice, s.currency)} → '
              '${formatMoney(s.sellPrice, s.currency)}',
              style: mutedStyle,
            ),
            const SizedBox(height: 8),
            ResultText(
              amount: s.resultAmount,
              pct: s.resultPct,
              currency: s.currency,
            ),
            const Divider(height: 20),
            SaleComparisonBlock(sale: s),
          ],
        ),
      ),
    );
  }
}


/// Varias ventas de la misma acción: tarjeta grande con el total y, al
/// abrirla, cada venta por fecha.
class _SaleGroupCard extends StatelessWidget {
  const _SaleGroupCard({
    required this.sales,
    required this.expanded,
    required this.onToggle,
  });

  final List<Sale> sales;
  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final first = sales.first;

    var amount = 0.0;
    var cost = 0.0;
    for (final s in sales) {
      amount += s.resultAmount;
      cost += s.buyPrice * s.quantity;
    }
    final pct = cost > 0 ? amount / cost * 100 : 0.0;

    final header = InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        first.ticker,
                        style: textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      TagChip(first.market.label),
                      TagChip(first.assetType.label),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${sales.length} ventas',
                    style: textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Total', style: textTheme.labelSmall),
                ResultText(amount: amount, pct: pct, currency: first.currency),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Icon(expanded ? Icons.expand_less : Icons.expand_more),
            ),
          ],
        ),
      ),
    );

    final Widget body;
    if (expanded) {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Column(
          children: [
            for (final s in sales)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _SaleCard(sale: s, inGroup: true),
              ),
          ],
        ),
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          children: [
            const Divider(height: 8),
            for (final s in sales)
              ResultRow(
                label: formatDate(s.saleDate),
                amount: s.resultAmount,
                pct: s.resultPct,
                currency: s.currency,
              ),
          ],
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: body,
          ),
        ],
      ),
    );
  }
}
