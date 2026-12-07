import 'dart:async';

import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/inputs.dart';
import '../data/investment_repository.dart';
import '../models/broker.dart';
import '../models/enums.dart';
import '../models/purchase.dart';
import '../prices/cedear_ratios.dart';
import '../widgets/broker_dialog.dart';

const String _newBrokerValue = '__new_broker__';

/// Formulario para registrar una compra.
class RegisterPurchaseScreen extends StatefulWidget {
  const RegisterPurchaseScreen({super.key});

  @override
  State<RegisterPurchaseScreen> createState() => _RegisterPurchaseScreenState();
}

class _RegisterPurchaseScreenState extends State<RegisterPurchaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tickerCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _commissionCtrl = TextEditingController();
  final _ratioCtrl = TextEditingController();
  final _repo = InvestmentRepository.instance;

  StreamSubscription<List<Broker>>? _brokersSub;
  List<Broker> _brokers = const [];
  String? _brokerId;
  String? _brokerError;

  Market _market = Market.byma;
  AssetType _assetType = AssetType.stock;
  DateTime _date = dateOnly(DateTime.now());

  /// Si el usuario tocó la comisión a mano, dejamos de recalcularla sola.
  bool _commissionEdited = false;
  bool _saving = false;
  String? _saveError;

  static final RegExp _tickerRegex = RegExp(r'^[A-Z0-9.\-]{1,12}$');

  @override
  void initState() {
    super.initState();
    _brokersSub = _repo.watchBrokers().listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _brokers = list;
          _recalcCommission();
        });
      },
      onError: (_) {
        if (mounted) {
          setState(() => _saveError = 'No pudimos cargar los brokers.');
        }
      },
    );
  }

  @override
  void dispose() {
    _brokersSub?.cancel();
    _tickerCtrl.dispose();
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    _commissionCtrl.dispose();
    _ratioCtrl.dispose();
    super.dispose();
  }

  Broker? get _broker {
    for (final b in _brokers) {
      if (b.id == _brokerId) return b;
    }
    return null;
  }

  String get _currency => _market.currency;

  /// Calcula la comisión con la tabla del broker (si no fue editada a mano).
  /// Se llama dentro de setState o antes de redibujar.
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

  Future<void> _onBrokerChanged(String? value) async {
    if (value == _newBrokerValue) {
      await _addBroker();
      return;
    }
    setState(() {
      _brokerId = value;
      _brokerError = null;
      _recalcCommission();
    });
  }

  Future<void> _addBroker() async {
    final broker = await showBrokerDialog(context);
    if (broker == null || !mounted) return;
    final id = await _repo.saveBroker(broker);
    if (!mounted) return;
    setState(() {
      _brokerId = id;
      _brokerError = null;
    });
  }

  Future<void> _editBroker() async {
    final current = _broker;
    if (current == null) return;
    final edited = await showBrokerDialog(context, broker: current);
    if (edited == null) return;
    await _repo.saveBroker(edited);
  }

  /// Completa el ratio con el valor de un listado público (corregible).
  Future<void> _suggestRatio() async {
    final ticker = _tickerCtrl.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (ticker.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Primero escribí el ticker.')),
      );
      return;
    }
    final ratio = await CedearRatios.instance.suggest(ticker);
    if (!mounted) return;
    if (ratio == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('No encontramos el ratio de ${ticker.toUpperCase()}. '
              'Ingresalo a mano.'),
        ),
      );
      return;
    }
    setState(() => _ratioCtrl.text = plainNumber(ratio));
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Ratio sugerido por un listado público. Verificalo.'),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: dateOnly(DateTime.now()),
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  Future<void> _save() async {
    final formOk = _formKey.currentState!.validate();
    final broker = _broker;
    setState(() => _brokerError = broker == null ? 'Elegí un broker.' : null);
    if (!formOk || broker == null || broker.id == null) return;

    FocusScope.of(context).unfocus();

    final qty = parseNumber(_qtyCtrl.text)!;
    final price = parseNumber(_priceCtrl.text)!;
    final commission = parseNumber(_commissionCtrl.text) ?? 0;
    final ratio = parseNumber(_ratioCtrl.text);

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      await _repo.addPurchase(
        Purchase(
          brokerId: broker.id!,
          brokerName: broker.name,
          ticker: _tickerCtrl.text.trim().toUpperCase(),
          market: _market,
          assetType: _assetType,
          currency: _currency,
          quantity: qty,
          pricePerShare: price,
          purchaseDate: _date,
          commission: commission,
          cedearRatio: _assetType == AssetType.cedear ? ratio : null,
          createdAt: DateTime.now(),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Compra registrada.')));
      Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'No pudimos guardar la compra. Intentá de nuevo.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final selectedBroker = _broker;
    final dropdownValue = selectedBroker?.id;

    final qty = parseNumber(_qtyCtrl.text);
    final price = parseNumber(_priceCtrl.text);
    final gross = (qty != null && price != null) ? qty * price : null;
    final commission = parseNumber(_commissionCtrl.text) ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Registrar inversión')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // ---------------------------------------------------- Broker
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: 'Broker',
                        border: const OutlineInputBorder(),
                        errorText: _brokerError,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          isDense: true,
                          value: dropdownValue,
                          hint: const Text('Elegí un broker'),
                          items: [
                            for (final b in _brokers)
                              DropdownMenuItem<String>(
                                value: b.id,
                                child: Text(b.name),
                              ),
                            const DropdownMenuItem<String>(
                              value: _newBrokerValue,
                              child: Row(
                                children: [
                                  Icon(Icons.add, size: 20),
                                  SizedBox(width: 8),
                                  Text('Agregar nuevo broker'),
                                ],
                              ),
                            ),
                          ],
                          onChanged: _saving ? null : _onBrokerChanged,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Editar comisiones del broker',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed:
                        (_saving || selectedBroker == null) ? null : _editBroker,
                  ),
                ],
              ),
              if (selectedBroker != null) ...[
                const SizedBox(height: 6),
                Text(
                  selectedBroker.hasFees
                      ? 'Comisión ${plainNumber(selectedBroker.commissionPct)}% '
                          '+ derechos ${plainNumber(selectedBroker.marketFeesPct)}% '
                          '+ IVA ${plainNumber(selectedBroker.ivaPct)}%'
                      : 'Este broker no tiene comisiones cargadas. '
                          'Tocá el lápiz para completarlas.',
                  style: textTheme.bodySmall?.copyWith(
                    color: selectedBroker.hasFees
                        ? scheme.onSurfaceVariant
                        : scheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // ---------------------------------------------- Mercado y tipo
              Text('Mercado', style: textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<Market>(
                segments: const [
                  ButtonSegment(
                    value: Market.byma,
                    label: Text('BYMA (pesos)'),
                  ),
                  ButtonSegment(
                    value: Market.us,
                    label: Text('EE.UU. (dólares)'),
                  ),
                ],
                selected: {_market},
                onSelectionChanged: _saving
                    ? null
                    : (s) => setState(() {
                          _market = s.first;
                          if (_market == Market.us) {
                            _assetType = AssetType.stock;
                          }
                        }),
              ),
              const SizedBox(height: 16),
              Text('Tipo de activo', style: textTheme.labelLarge),
              const SizedBox(height: 8),
              SegmentedButton<AssetType>(
                segments: [
                  const ButtonSegment(
                    value: AssetType.stock,
                    label: Text('Acción'),
                  ),
                  ButtonSegment(
                    value: AssetType.cedear,
                    label: const Text('CEDEAR'),
                    enabled: _market == Market.byma,
                  ),
                ],
                selected: {_assetType},
                onSelectionChanged: _saving
                    ? null
                    : (s) => setState(() => _assetType = s.first),
              ),
              const SizedBox(height: 20),

              // ------------------------------------------------------ Datos
              TextFormField(
                controller: _tickerCtrl,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enabled: !_saving,
                decoration: const InputDecoration(
                  labelText: 'Ticker',
                  hintText: 'Ej.: NVDA',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final t = (v ?? '').trim().toUpperCase();
                  if (t.isEmpty) return 'Ingresá el ticker.';
                  if (!_tickerRegex.hasMatch(t)) {
                    return 'Solo letras, números, punto o guion.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _qtyCtrl,
                enabled: !_saving,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                onChanged: (_) => setState(_recalcCommission),
                decoration: const InputDecoration(
                  labelText: 'Cantidad comprada',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final n = parseNumber(v);
                  if (n == null || n <= 0) return 'Ingresá una cantidad mayor a 0.';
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
                  labelText: 'Precio por acción',
                  prefixText: '${currencySymbol(_currency)} ',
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
                    labelText: 'Fecha de compra',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                  child: Text(formatDate(_date)),
                ),
              ),
              if (_assetType == AssetType.cedear) ...[
                const SizedBox(height: 16),
                TextFormField(
                  controller: _ratioCtrl,
                  enabled: !_saving,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: kDecimalInput,
                  decoration: InputDecoration(
                    labelText: 'Ratio del CEDEAR (opcional)',
                    helperText:
                        'CEDEARs que equivalen a 1 acción original. Ej.: 10. '
                        'Lo vamos a usar para pasar a dólares.',
                    helperMaxLines: 2,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: 'Sugerir ratio',
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      onPressed: _saving ? null : _suggestRatio,
                    ),
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return null;
                    final n = parseNumber(v);
                    if (n == null || n <= 0) return 'Ingresá un ratio válido.';
                    return null;
                  },
                ),
              ],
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
                  prefixText: '${currencySymbol(_currency)} ',
                  helperText: _commissionEdited
                      ? 'Editada a mano.'
                      : 'Calculada con los costos del broker. Podés corregirla.',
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

              // ---------------------------------------------------- Resumen
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _SummaryRow(
                        'Monto de la compra',
                        gross == null ? '—' : formatMoney(gross, _currency),
                      ),
                      _SummaryRow(
                        'Comisión e impuestos',
                        formatMoney(commission, _currency),
                      ),
                      const Divider(),
                      _SummaryRow(
                        'Total',
                        gross == null
                            ? '—'
                            : formatMoney(gross + commission, _currency),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 12),
                Text(_saveError!, style: TextStyle(color: scheme.error)),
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
                    : const Text('Registrar compra'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value, {this.bold = false});

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontWeight: bold ? FontWeight.bold : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}
