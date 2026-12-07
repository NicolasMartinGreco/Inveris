import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/inputs.dart';
import '../data/investment_repository.dart';
import '../models/broker.dart';
import '../models/purchase.dart';
import '../prices/comparison_store.dart';
import '../widgets/comparison_summary.dart';
import '../widgets/result_text.dart';

/// Registrar la venta (total o parcial) de una compra.
class SellScreen extends StatefulWidget {
  const SellScreen({super.key, required this.purchase});

  final Purchase purchase;

  @override
  State<SellScreen> createState() => _SellScreenState();
}

class _SellScreenState extends State<SellScreen> {
  final _formKey = GlobalKey<FormState>();
  final _repo = InvestmentRepository.instance;
  late final TextEditingController _qtyCtrl;
  final _priceCtrl = TextEditingController();
  final _commissionCtrl = TextEditingController();

  Broker? _broker;
  DateTime _date = dateOnly(DateTime.now());
  bool _commissionEdited = false;
  bool _saving = false;
  String? _error;

  // Comparación con la acción de referencia (si está activada al vender).
  String? _refTicker;
  double? _refBuy;
  double? _refSell;
  String? _refError;
  bool _refLoading = false;
  Future<void>? _refFuture;
  int _refRequest = 0;

  Purchase get _p => widget.purchase;

  @override
  void initState() {
    super.initState();
    // Por defecto se vende todo lo que queda de esta compra.
    _qtyCtrl = TextEditingController(text: plainNumber(_p.remaining));
    final ref = ComparisonStore.instance.reference;
    _refTicker = (ref != null && ref.toUpperCase() != _p.ticker.toUpperCase())
        ? ref
        : null;
    _refFuture = _loadReference();
    _loadBroker();
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _commissionCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadBroker() async {
    try {
      final broker = await _repo.getBroker(_p.brokerId);
      if (!mounted) return;
      setState(() {
        _broker = broker;
        _recalcCommission();
      });
    } catch (_) {
      // Sin tabla de costos: la comisión se completa a mano.
    }
  }

  /// Trae los cierres de la referencia del día de la compra y del día de la
  /// venta. Solo depende de las fechas, no del precio que se escriba.
  Future<void> _loadReference() async {
    final ref = _refTicker;
    if (ref == null) return;

    final request = ++_refRequest;
    _refBuy = null;
    _refSell = null;
    _refError = null;

    // Vender el mismo día de la compra: no hay período que comparar.
    if (!_date.isAfter(dateOnly(_p.purchaseDate))) {
      _refLoading = false;
      return;
    }

    _refLoading = true;
    try {
      final store = ComparisonStore.instance;
      final closes = await Future.wait([
        store.closeOn(ref, _p.purchaseDate),
        store.closeOn(ref, _date),
      ]);
      if (!mounted || request != _refRequest) return;
      setState(() {
        _refBuy = closes[0];
        _refSell = closes[1];
        _refLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _refRequest) return;
      setState(() {
        _refError = '$e';
        _refLoading = false;
      });
    }
  }

  void _recalcCommission() {
    if (_commissionEdited) return;
    final qty = parseNumber(_qtyCtrl.text);
    final price = parseNumber(_priceCtrl.text);
    final broker = _broker;
    if (qty == null || price == null || broker == null) {
      _commissionCtrl.text = '';
      return;
    }
    _commissionCtrl.text = broker.feeFor(qty * price).toStringAsFixed(2);
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final first = dateOnly(_p.purchaseDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first,
      lastDate: today.isBefore(first) ? first : today,
    );
    if (picked == null) return;
    setState(() {
      _date = dateOnly(picked);
      _refFuture = _loadReference();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final qty = parseNumber(_qtyCtrl.text)!;
    final price = parseNumber(_priceCtrl.text)!;
    final commission = parseNumber(_commissionCtrl.text) ?? 0;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _repo.registerSale(
        purchase: _p,
        quantity: qty,
        sellPrice: price,
        saleDate: _date,
        saleCommission: commission,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((route) => route.isFirst);
      messenger.showSnackBar(
        const SnackBar(content: Text('Venta registrada.')),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No pudimos guardar la venta. Intentá de nuevo.';
      });
    }
  }

  /// Comparación de esta venta con la acción de referencia.
  Widget _buildReference(double? myPct) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final muted =
        textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final ref = _refTicker!;

    if (!_date.isAfter(dateOnly(_p.purchaseDate))) {
      return Text(
        'Vendés el mismo día que compraste: no hay un período para comparar '
        'con $ref.',
        style: muted,
      );
    }

    if (_refLoading) {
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
    }

    final buy = _refBuy;
    final sell = _refSell;
    if (_refError != null || buy == null || sell == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No pudimos obtener los precios de $ref.',
            style: TextStyle(color: scheme.error),
          ),
          if (_refError != null) Text(_refError!, style: muted),
          Text(
            'Si registrás la venta ahora, queda sin comparación.',
            style: muted,
          ),
          TextButton(
            onPressed: () => setState(() => _refFuture = _loadReference()),
            child: const Text('Reintentar'),
          ),
        ],
      );
    }

    final refPct = (sell / buy - 1) * 100;

    if (myPct == null) {
      return Text(
        '$ref rindió ${formatPct(refPct)} en este período. Completá cantidad '
        'y precio para ver la diferencia.',
        style: muted,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ComparisonSummary(
          myLabel: 'Esta venta',
          myPct: myPct,
          refTicker: ref,
          refPct: refPct,
          currencyNote: _p.currency != 'USD',
        ),
        const SizedBox(height: 4),
        Text(
          'Se mide con los cierres de $ref del ${formatDate(_p.purchaseDate)} '
          'y del ${formatDate(_date)}. Sin comisiones.',
          style: muted,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final p = _p;

    final qty = parseNumber(_qtyCtrl.text);
    final price = parseNumber(_priceCtrl.text);
    final double? resultAmount =
        (qty != null && qty > 0 && price != null && price > 0)
            ? (price - p.pricePerShare) * qty
            : null;
    final double? resultPct =
        (qty != null && qty > 0 && price != null && price > 0)
            ? (price / p.pricePerShare - 1) * 100
            : null;

    return Scaffold(
      appBar: AppBar(title: Text('Vender ${p.ticker}')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Compra del ${formatDate(p.purchaseDate)}',
                        style: textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Quedan ${formatQty(p.remaining)} de ${formatQty(p.quantity)} · '
                        'comprada a ${formatMoney(p.pricePerShare, p.currency)}',
                        style: textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              TextFormField(
                controller: _qtyCtrl,
                enabled: !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                onChanged: (_) => setState(_recalcCommission),
                decoration: InputDecoration(
                  labelText: 'Cantidad a vender',
                  helperText: 'Máximo ${formatQty(p.remaining)}',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = parseNumber(v);
                  if (n == null || n <= 0) return 'Ingresá una cantidad mayor a 0.';
                  if (n > p.remaining + 1e-9) {
                    return 'No podés vender más de ${formatQty(p.remaining)}.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _priceCtrl,
                enabled: !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                onChanged: (_) => setState(_recalcCommission),
                decoration: InputDecoration(
                  labelText: 'Precio de venta por acción',
                  prefixText: '${currencySymbol(p.currency)} ',
                  border: const OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = parseNumber(v);
                  if (n == null || n <= 0) return 'Ingresá un precio mayor a 0.';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              InkWell(
                onTap: _saving ? null : _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Fecha de venta',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(formatDate(_date)),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _commissionCtrl,
                enabled: !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                onChanged: (_) => setState(() => _commissionEdited = true),
                decoration: InputDecoration(
                  labelText: 'Comisión e impuestos',
                  prefixText: '${currencySymbol(p.currency)} ',
                  helperText: _broker == null
                      ? 'No encontramos los costos del broker: completala a mano.'
                      : (_commissionEdited
                          ? 'Editada a mano.'
                          : 'Calculada con los costos de ${_broker!.name}.'),
                  helperMaxLines: 2,
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Recalcular',
                    icon: const Icon(Icons.refresh),
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _commissionEdited = false;
                              _recalcCommission();
                            }),
                  ),
                ),
                validator: (v) {
                  if ((v ?? '').trim().isEmpty) return null;
                  final n = parseNumber(v);
                  if (n == null || n < 0) return 'Ingresá un monto válido.';
                  return null;
                },
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resultado frente a la compra',
                        style: textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      if (resultAmount != null && resultPct != null)
                        ResultText(
                          amount: resultAmount,
                          pct: resultPct,
                          currency: p.currency,
                          large: true,
                        )
                      else
                        Text(
                          'Completá cantidad y precio para verlo.',
                          style: textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        'No incluye comisiones.',
                        style: textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      if (_refTicker != null) ...[
                        const Divider(height: 28),
                        Text(
                          'Comparación con $_refTicker',
                          style: textTheme.labelLarge,
                        ),
                        const SizedBox(height: 8),
                        _buildReference(resultPct),
                        const SizedBox(height: 4),
                        Text(
                          'Es solo una vista previa: en Ventas la comparación '
                          'se recalcula con la referencia que tengas elegida.',
                          style: textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Registrar venta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
