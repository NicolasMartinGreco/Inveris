import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../data/investment_repository.dart';
import '../models/enums.dart';
import '../models/purchase.dart';
import '../prices/cedear_ratios.dart';
import '../prices/comparison_store.dart';
import '../prices/position_metrics.dart';
import '../prices/price_service.dart';
import '../prices/price_store.dart';
import '../widgets/comparison_summary.dart';
import '../widgets/info_row.dart';
import '../widgets/ratio_dialog.dart';
import '../widgets/result_row.dart';
import '../widgets/tag_chip.dart';
import 'sell_screen.dart';

/// Detalle de una compra: precio actual, cambio diario y total, el mismo
/// rendimiento en la otra moneda y, para CEDEARs, en su mercado original.
/// Desde acá se registra la venta.
class PurchaseDetailScreen extends StatefulWidget {
  const PurchaseDetailScreen({super.key, required this.purchase});

  final Purchase purchase;

  @override
  State<PurchaseDetailScreen> createState() => _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends State<PurchaseDetailScreen> {
  final PriceStore _store = PriceStore.instance;
  final PriceService _prices = PriceService.instance;

  late double? _ratio = widget.purchase.cedearRatio;

  double? _fxBuy;
  String? _fxBuyError;
  double? _usBuyClose;
  String? _usBuyError;
  bool _loadingHistory = true;

  Purchase get _p => widget.purchase;
  bool get _isCedear => _p.assetType == AssetType.cedear;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  /// Datos históricos que no cambian (se guardan una sola vez).
  Future<void> _loadHistory() async {
    setState(() {
      _loadingHistory = true;
      _fxBuyError = null;
      _usBuyError = null;
    });

    await Future.wait([
      _loadFxBuy(),
      if (_isCedear) _loadUsBuy(),
    ]);

    if (mounted) setState(() => _loadingHistory = false);
  }

  Future<void> _loadFxBuy() async {
    try {
      final v = await _prices.fxOn(_p.purchaseDate);
      if (mounted) setState(() => _fxBuy = v);
    } catch (e) {
      if (mounted) setState(() => _fxBuyError = '$e');
    }
  }

  Future<void> _loadUsBuy() async {
    try {
      final v = await _prices.usCloseOn(_p.ticker, _p.purchaseDate);
      if (mounted) setState(() => _usBuyClose = v);
    } catch (e) {
      if (mounted) setState(() => _usBuyError = '$e');
    }
  }

  Future<void> _setRatio() async {
    final suggested = await CedearRatios.instance.suggest(_p.ticker);
    if (!mounted) return;
    final value = await showRatioDialog(
      context,
      ticker: _p.ticker,
      suggested: suggested,
    );
    final id = _p.id;
    if (value == null || id == null) return;
    await InvestmentRepository.instance.updateCedearRatio(id, value);
    if (mounted) setState(() => _ratio = value);
  }

  Future<void> _confirmDelete() async {
    final id = _p.id;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar esta compra?'),
        content: Text(
          'Se borra la compra de ${_p.ticker} del ${formatDate(_p.purchaseDate)}. '
          'Usalo si la cargaste con un error. No se puede deshacer.',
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
    if (ok != true || !mounted) return;
    try {
      await InvestmentRepository.instance.deletePurchase(id);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(const SnackBar(content: Text('Compra borrada.')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pudimos borrar la compra. Intentá de nuevo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final textTheme = Theme.of(context).textTheme;
    final partiallySold = p.soldQuantity > 1e-9;

    return Scaffold(
      appBar: AppBar(
        title: Text(p.ticker),
        actions: [
          ListenableBuilder(
            listenable: _store,
            builder: (context, _) => _store.refreshing
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : IconButton(
                    tooltip: 'Actualizar precios',
                    icon: const Icon(Icons.refresh),
                    onPressed: _store.refresh,
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Text(
                    p.ticker,
                    style: textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 12),
                  TagChip(p.market.label),
                  const SizedBox(width: 6),
                  TagChip(p.assetType.label),
                ],
              ),
              const SizedBox(height: 16),
              _SectionCard(
                title: 'Rendimiento en ${p.currency == 'ARS' ? 'pesos' : 'dólares'}',
                child: _buildPriceSection(),
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Rendimiento en ${p.currency == 'ARS' ? 'dólares' : 'pesos'}',
                child: _buildOtherCurrencySection(),
              ),
              if (_isCedear) ...[
                const SizedBox(height: 12),
                _SectionCard(
                  title: 'En su mercado original (EE.UU.)',
                  child: _buildOriginalMarketSection(),
                ),
              ],
              // Comparación con la acción de referencia (si está activada).
              ListenableBuilder(
                listenable: ComparisonStore.instance,
                builder: (context, _) {
                  final ref = ComparisonStore.instance.reference;
                  if (ref == null) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _SectionCard(
                      title: 'Comparación con $ref',
                      child: ComparisonBlock(purchase: p, showTitle: false),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _SectionCard(
                title: 'Tu compra',
                child: Column(
                  children: [
                    InfoRow('Fecha de compra', formatDate(p.purchaseDate)),
                    InfoRow('Broker', p.brokerName),
                    InfoRow('Cantidad comprada', formatQty(p.quantity)),
                    if (partiallySold)
                      InfoRow('Cantidad vendida', formatQty(p.soldQuantity)),
                    InfoRow('Cantidad en cartera', formatQty(p.remaining)),
                    InfoRow(
                      'Precio de compra',
                      formatMoney(p.pricePerShare, p.currency),
                    ),
                    InfoRow(
                      'Monto de la compra',
                      formatMoney(p.invested, p.currency),
                    ),
                    InfoRow(
                      'Comisión e impuestos',
                      formatMoney(p.commission, p.currency),
                    ),
                    if (_isCedear)
                      InfoRow(
                        'Ratio del CEDEAR',
                        _ratio == null ? 'No cargado' : formatQty(_ratio!),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => SellScreen(purchase: p)),
                ),
                icon: const Icon(Icons.sell_outlined),
                label: const Text('Registrar venta'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
              const SizedBox(height: 8),
              if (partiallySold)
                Text(
                  'Esta compra ya tiene ventas registradas, por eso no se puede borrar.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                )
              else
                TextButton.icon(
                  onPressed: _confirmDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Borrar compra'),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------- Moneda del mercado

  Widget _buildPriceSection() {
    final p = _p;
    final result = _store.resultFor(p);
    final quote = result?.quote;

    if (quote == null) {
      return _Pending(
        loading: result == null,
        error: result?.error,
        text: 'Cargando precio…',
      );
    }

    final m = PositionMetrics(
      purchase: p,
      price: quote.price,
      previousClose: quote.previousClose,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('Precio actual', formatMoney(m.price, p.currency)),
        InfoRow(
          'Cierre anterior',
          quote.previousClose == null
              ? 'No disponible'
              : formatMoney(quote.previousClose!, p.currency),
        ),
        InfoRow('Valor en cartera', formatMoney(m.value, p.currency)),
        const SizedBox(height: 4),
        ResultRow(
          label: 'Cambio de hoy',
          amount: m.dayAmount,
          pct: m.dayPct,
          currency: p.currency,
        ),
        ResultRow(
          label: 'Total desde la compra',
          amount: m.totalAmount,
          pct: m.totalPct,
          currency: p.currency,
        ),
        const SizedBox(height: 8),
        _Footnote(
          'Fuente: ${quote.source}'
          '${quote.time != null ? ' · ${formatTime(quote.time!)}' : ''}. '
          'Los montos son de lo que queda en cartera.'
          '${result?.error != null ? '\nNo se pudo actualizar: ${result!.error}' : ''}',
        ),
      ],
    );
  }

  // ------------------------------------------------------- Otra moneda

  Widget _buildOtherCurrencySection() {
    final p = _p;
    final quote = _store.resultFor(p)?.quote;
    final fxNow = _store.fxToday;

    if (quote == null) {
      return const _Pending(loading: true, text: 'Esperando el precio…');
    }
    if (fxNow == null) {
      return _Pending(
        loading: _store.refreshing,
        error: _store.fxError,
        text: 'Cargando el dólar oficial…',
      );
    }
    if (_fxBuy == null) {
      return _Pending(
        loading: _loadingHistory,
        error: _fxBuyError,
        text: 'Buscando el dólar del día de la compra…',
        onRetry: _loadHistory,
      );
    }

    final v = CurrencyView.convert(
      purchase: p,
      nowPrice: quote.price,
      fxNow: fxNow,
      fxBuy: _fxBuy!,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('Dólar oficial hoy', formatMoney(fxNow, 'ARS')),
        InfoRow(
          'Dólar oficial el ${formatDate(p.purchaseDate)}',
          formatMoney(_fxBuy!, 'ARS'),
        ),
        InfoRow('Precio de compra', formatMoney(v.buyPrice, v.currency)),
        InfoRow('Precio actual', formatMoney(v.nowPrice, v.currency)),
        InfoRow('Valor en cartera', formatMoney(v.value, v.currency)),
        const SizedBox(height: 4),
        ResultRow(
          label: 'Total desde la compra',
          amount: v.amount,
          pct: v.pct,
          currency: v.currency,
        ),
        const SizedBox(height: 8),
        const _Footnote(
          'Dólar oficial (Banco Nación, venta): el del día de la compra para '
          'el precio de compra y el de hoy para el precio actual.',
        ),
      ],
    );
  }

  // ----------------------------------------------- CEDEAR: mercado original

  Widget _buildOriginalMarketSection() {
    final p = _p;
    final ratio = _ratio;

    if (ratio == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Para ver el valor en dólares según la acción original hace falta '
            'el ratio del CEDEAR.',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _setRatio,
            icon: const Icon(Icons.tune),
            label: const Text('Cargar ratio'),
          ),
        ],
      );
    }

    final us = _store.underlyingFor(p)?.quote;
    final underlyingResult = _store.underlyingFor(p);

    if (us == null) {
      return _Pending(
        loading: underlyingResult == null,
        error: underlyingResult?.error,
        text: 'Cargando el precio en EE.UU.…',
      );
    }
    if (_usBuyClose == null) {
      return _Pending(
        loading: _loadingHistory,
        error: _usBuyError,
        text: 'Buscando el cierre de EE.UU. del día de la compra…',
        onRetry: _loadHistory,
      );
    }

    final nowUsd = us.price / ratio;
    final buyUsd = _usBuyClose! / ratio;
    final pct = (nowUsd / buyUsd - 1) * 100;
    final amount = (nowUsd - buyUsd) * p.remaining;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow('Precio de ${p.ticker} en EE.UU. hoy', formatMoney(us.price, 'USD')),
        InfoRow(
          'Cierre en EE.UU. el ${formatDate(p.purchaseDate)}',
          formatMoney(_usBuyClose!, 'USD'),
        ),
        InfoRow('Ratio', '${formatQty(ratio)} CEDEARs = 1 acción'),
        InfoRow('Valor por CEDEAR hoy', formatMoney(nowUsd, 'USD')),
        InfoRow('Valor por CEDEAR en la compra', formatMoney(buyUsd, 'USD')),
        const SizedBox(height: 4),
        ResultRow(
          label: 'Total desde la compra',
          amount: amount,
          pct: pct,
          currency: 'USD',
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _setRatio,
          child: const Text('Corregir ratio'),
        ),
        const _Footnote(
          'Compara el precio de la acción original en EE.UU., no tu precio '
          'de compra del CEDEAR: sirve para ver cuánto rindió el activo en '
          'su propio mercado.',
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );
  }
}

/// Estado de espera o de error de una sección.
class _Pending extends StatelessWidget {
  const _Pending({
    required this.loading,
    required this.text,
    this.error,
    this.onRetry,
  });

  final bool loading;
  final String text;
  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('No disponible', style: TextStyle(color: scheme.error)),
          const SizedBox(height: 4),
          Text(error!, style: Theme.of(context).textTheme.bodySmall),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      );
    }

    return Row(
      children: [
        if (loading) ...[
          const SizedBox(
            height: 14,
            width: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}
