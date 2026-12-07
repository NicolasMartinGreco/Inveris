import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../data/investment_repository.dart';
import '../models/enums.dart';
import '../models/purchase.dart';
import '../prices/comparison_store.dart';
import '../prices/position_metrics.dart';
import '../prices/price_store.dart';
import '../widgets/comparison_bar.dart';
import '../widgets/comparison_summary.dart';
import '../widgets/register_investment_banner.dart';
import '../widgets/result_row.dart';
import '../widgets/tag_chip.dart';
import 'purchase_detail_screen.dart';
import 'register_purchase_screen.dart';

/// Home: la "tenencia" del usuario.
///
/// - Cada compra es una tarjeta compacta (acción, fecha y TOTAL). Con la
///   flecha se despliega el detalle; tocando la tarjeta se abre la pantalla
///   completa de la compra.
/// - Si hay más de una compra de la misma acción, se agrupan en una tarjeta
///   grande que, al abrirse, muestra cada compra por separado.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Stream<List<Purchase>> _stream =
      InvestmentRepository.instance.watchOpenPurchases();
  final PriceStore _store = PriceStore.instance;

  /// Qué grupos y tarjetas están desplegados. Se guardan acá (y no en cada
  /// tarjeta) para que no se pierdan al actualizar precios o al deslizar.
  final Set<String> _openGroups = {};
  final Set<String> _openCards = {};

  @override
  void initState() {
    super.initState();
    _store.startAutoRefresh();
  }

  @override
  void dispose() {
    _store.stopAutoRefresh();
    super.dispose();
  }

  void _registerInvestment() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const RegisterPurchaseScreen()),
    );
  }

  void _openDetail(Purchase purchase) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseDetailScreen(purchase: purchase),
      ),
    );
  }

  void _toggle(Set<String> set, String key) {
    setState(() {
      if (!set.remove(key)) set.add(key);
    });
  }

  String _cardKey(Purchase p) => p.id ?? '${p.ticker}-${p.purchaseDate}';

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Purchase>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No pudimos cargar tus inversiones. Revisá tu conexión y '
                'volvé a entrar.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final purchases = snapshot.data!;

        if (purchases.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: RegisterInvestmentBanner(
                prominent: true,
                onTap: _registerInvestment,
              ),
            ),
          );
        }

        // Avisa qué precios seguir (fuera del build para no redibujar en él).
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _store.watch(purchases);
          ComparisonStore.instance.watch(purchases);
        });

        final groups = _groupPurchases(purchases);

        return ListenableBuilder(
          listenable: _store,
          builder: (context, _) => Column(
            children: [
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _store.refresh,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    itemCount: groups.length + 2,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return _SummaryCard(purchases: purchases, store: _store);
                      }
                      if (i == 1) return const ComparisonBar();
                      final group = groups[i - 2];

                      // Una sola compra de esa acción: tarjeta suelta.
                      if (group.purchases.length == 1) {
                        final p = group.purchases.first;
                        return _PurchaseCard(
                          purchase: p,
                          result: _store.resultFor(p),
                          expanded: _openCards.contains(_cardKey(p)),
                          onToggle: () => _toggle(_openCards, _cardKey(p)),
                          onTap: () => _openDetail(p),
                        );
                      }

                      return _GroupCard(
                        purchases: group.purchases,
                        store: _store,
                        expanded: _openGroups.contains(group.key),
                        onToggle: () => _toggle(_openGroups, group.key),
                        isCardExpanded: (p) => _openCards.contains(_cardKey(p)),
                        onToggleCard: (p) => _toggle(_openCards, _cardKey(p)),
                        onOpen: _openDetail,
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: RegisterInvestmentBanner(onTap: _registerInvestment),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------- Agrupación

class _Group {
  _Group(this.key);

  final String key;
  final List<Purchase> purchases = [];
}

/// Agrupa por acción (mercado + tipo + ticker). Mantiene el orden: cada
/// grupo queda donde aparece su compra más reciente.
List<_Group> _groupPurchases(List<Purchase> purchases) {
  final groups = <String, _Group>{};
  for (final p in purchases) {
    final key = '${p.market.name}:${p.assetType.name}:${p.ticker}';
    groups.putIfAbsent(key, () => _Group(key)).purchases.add(p);
  }
  return groups.values.toList();
}

// ---------------------------------------------------------------- Resumen

/// Valor actual de toda la cartera, en pesos y en dólares (dólar oficial).
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.purchases, required this.store});

  final List<Purchase> purchases;
  final PriceStore store;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final fx = store.fxToday;

    var ars = 0.0;
    var usd = 0.0;
    var withoutPrice = 0;
    var fxMissing = false;

    for (final p in purchases) {
      final quote = store.resultFor(p)?.quote;
      if (quote == null) {
        withoutPrice++;
        continue;
      }
      final value = quote.price * p.remaining;
      if (p.currency == 'ARS') {
        ars += value;
        if (fx != null) {
          usd += value / fx;
        } else {
          fxMissing = true;
        }
      } else {
        usd += value;
        if (fx != null) {
          ars += value * fx;
        } else {
          fxMissing = true;
        }
      }
    }

    final updated = store.lastUpdate;
    final hasValues = withoutPrice < purchases.length;

    return Card(
      color: scheme.primaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Valor de tu cartera',
                  style: textTheme.labelLarge
                      ?.copyWith(color: scheme.onPrimaryContainer),
                ),
                const Spacer(),
                if (store.refreshing)
                  const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    tooltip: 'Actualizar precios',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.refresh, color: scheme.onPrimaryContainer),
                    onPressed: store.refresh,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              hasValues && !fxMissing
                  ? formatMoney(ars, 'ARS')
                  : (hasValues
                      ? 'Dólar no disponible'
                      : (!store.refreshing && updated != null
                          ? 'Sin precios disponibles'
                          : 'Cargando precios…')),
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: scheme.onPrimaryContainer,
              ),
            ),
            if (hasValues && !fxMissing)
              Text(
                formatMoney(usd, 'USD'),
                style: textTheme.titleMedium
                    ?.copyWith(color: scheme.onPrimaryContainer),
              ),
            const SizedBox(height: 8),
            Text(
              [
                if (fx != null) 'Dólar oficial ${formatMoney(fx, 'ARS')}',
                if (updated != null) 'Actualizado ${formatTime(updated)}',
                if (withoutPrice > 0 && hasValues) '$withoutPrice sin precio',
              ].join(' · '),
              style: textTheme.bodySmall
                  ?.copyWith(color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: 2),
            Text(
              'Los precios pueden tener hasta 20 minutos de demora.',
              style: textTheme.bodySmall
                  ?.copyWith(color: scheme.onPrimaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ Total (corto)

/// "Total +12,50%" y debajo el monto, con color de ganancia o pérdida.
class _TotalSummary extends StatelessWidget {
  const _TotalSummary({
    required this.amount,
    required this.pct,
    required this.currency,
  });

  final double amount;
  final double pct;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = amount < 0 ? MarketColors.loss : MarketColors.gain;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Total  ',
                style: textTheme.labelSmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              TextSpan(
                text: formatPct(pct),
                style: textTheme.titleMedium
                    ?.copyWith(color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
        Text(
          formatSignedMoney(amount, currency),
          style: textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}

// --------------------------------------------------------- Tarjeta de compra

/// Compra: compacta (acción, fecha y TOTAL). La flecha despliega el resto;
/// tocar la tarjeta abre el detalle completo.
class _PurchaseCard extends StatelessWidget {
  const _PurchaseCard({
    required this.purchase,
    required this.result,
    required this.expanded,
    required this.onToggle,
    required this.onTap,
    this.inGroup = false,
  });

  final Purchase purchase;
  final QuoteResult? result;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  /// Dentro de una tarjeta de grupo se dibuja con borde en vez de sombra.
  final bool inGroup;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final p = purchase;
    final quote = result?.quote;
    final metrics = quote == null
        ? null
        : PositionMetrics(
            purchase: p,
            price: quote.price,
            previousClose: quote.previousClose,
          );

    // Lado derecho de la parte compacta: el TOTAL (o su estado).
    Widget totalWidget;
    if (metrics != null) {
      totalWidget = _TotalSummary(
        amount: metrics.totalAmount,
        pct: metrics.totalPct,
        currency: p.currency,
      );
    } else if (result?.error != null) {
      totalWidget = Text(
        'Sin precio',
        style: textTheme.bodySmall?.copyWith(color: scheme.error),
      );
    } else {
      totalWidget = const SizedBox(
        height: 14,
        width: 14,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    final header = Row(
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
                    p.ticker,
                    style: textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  TagChip(p.market.label),
                  TagChip(p.assetType.label),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formatDate(p.purchaseDate),
                    style: textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        totalWidget,
        IconButton(
          tooltip: expanded ? 'Ver menos' : 'Ver más detalle',
          visualDensity: VisualDensity.compact,
          icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
          onPressed: onToggle,
        ),
      ],
    );

    final content = InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header,
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _ExpandedDetails(
                        purchase: p,
                        result: result,
                        metrics: metrics,
                        onOpen: onTap,
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );

    return inGroup
        ? Card.outlined(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: content,
          )
        : Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: content,
          );
  }
}

/// Lo que se ve al desplegar una tarjeta de compra.
class _ExpandedDetails extends StatelessWidget {
  const _ExpandedDetails({
    required this.purchase,
    required this.result,
    required this.metrics,
    required this.onOpen,
  });

  final Purchase purchase;
  final QuoteResult? result;
  final PositionMetrics? metrics;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final p = purchase;
    final m = metrics;
    final partiallySold = p.soldQuantity > 1e-9;

    final Widget priceSection;
    if (m != null) {
      priceSection = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Precio actual',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              Text(
                formatMoney(m.price, p.currency),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ResultRow(
            label: 'Hoy',
            amount: m.dayAmount,
            pct: m.dayPct,
            currency: p.currency,
          ),
          ResultRow(
            label: 'Total',
            amount: m.totalAmount,
            pct: m.totalPct,
            currency: p.currency,
          ),
          const SizedBox(height: 4),
          Text(
            'En cartera: ${formatMoney(m.value, p.currency)}',
            style: textTheme.titleMedium,
          ),
          if (result?.error != null)
            Text(
              'No se pudo actualizar. Se muestra el último precio.',
              style: textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
        ],
      );
    } else if (result?.error != null) {
      priceSection = Text(
        'Precio no disponible. Abrí el detalle para ver el motivo.',
        style: textTheme.bodyMedium?.copyWith(color: scheme.error),
      );
    } else {
      priceSection = Text(
        'Cargando precio…',
        style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              partiallySold
                  ? '${formatQty(p.remaining)} de ${formatQty(p.quantity)} acciones'
                  : '${formatQty(p.quantity)} acciones',
              style: textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            Text(
              'compra a ${formatMoney(p.pricePerShare, p.currency)}',
              style: textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 8),
        priceSection,
        ComparisonBlock(purchase: p, topPadding: 12),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: onOpen,
            icon: const Icon(Icons.arrow_forward, size: 18),
            label: const Text('Ver detalle completo'),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------- Tarjeta de grupo

/// Varias compras de la misma acción. Cerrada: una línea por compra con su
/// fecha y TOTAL. Abierta: cada compra como tarjeta propia.
class _GroupCard extends StatelessWidget {
  const _GroupCard({
    required this.purchases,
    required this.store,
    required this.expanded,
    required this.onToggle,
    required this.isCardExpanded,
    required this.onToggleCard,
    required this.onOpen,
  });

  final List<Purchase> purchases;
  final PriceStore store;
  final bool expanded;
  final VoidCallback onToggle;
  final bool Function(Purchase) isCardExpanded;
  final void Function(Purchase) onToggleCard;
  final void Function(Purchase) onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final first = purchases.first;

    // Total de todas las compras de la acción, sobre lo que queda en cartera.
    var amount = 0.0;
    var cost = 0.0;
    var withPrice = 0;
    for (final p in purchases) {
      final quote = store.resultFor(p)?.quote;
      if (quote == null) continue;
      withPrice++;
      amount += (quote.price - p.pricePerShare) * p.remaining;
      cost += p.pricePerShare * p.remaining;
    }
    final missing = purchases.length - withPrice;

    // Solo se muestra el círculo mientras falte consultar alguna compra; si
    // todas ya respondieron y ninguna tiene precio, se dice "Sin precio".
    final pending = purchases.any((p) => store.resultFor(p) == null);

    Widget totalWidget;
    if (withPrice > 0 && cost > 0) {
      totalWidget = _TotalSummary(
        amount: amount,
        pct: amount / cost * 100,
        currency: first.currency,
      );
    } else if (!pending) {
      totalWidget = Text(
        'Sin precio',
        style: textTheme.bodySmall?.copyWith(color: scheme.error),
      );
    } else {
      totalWidget = const SizedBox(
        height: 14,
        width: 14,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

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
                    '${purchases.length} compras'
                    '${missing > 0 && withPrice > 0 ? ' · $missing sin precio' : ''}',
                    style: textTheme.bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            totalWidget,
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
            for (final p in purchases)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _PurchaseCard(
                  purchase: p,
                  result: store.resultFor(p),
                  expanded: isCardExpanded(p),
                  onToggle: () => onToggleCard(p),
                  onTap: () => onOpen(p),
                  inGroup: true,
                ),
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
            for (final p in purchases)
              Builder(builder: (context) {
                final quote = store.resultFor(p)?.quote;
                final m = quote == null
                    ? null
                    : PositionMetrics(purchase: p, price: quote.price);
                return ResultRow(
                  label: formatDate(p.purchaseDate),
                  amount: m?.totalAmount,
                  pct: m?.totalPct,
                  currency: p.currency,
                );
              }),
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
