import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/inputs.dart';
import '../models/broker.dart';

/// Diálogo para crear un broker nuevo o editar sus costos.
/// Devuelve el [Broker] cargado, o null si se cancela.
Future<Broker?> showBrokerDialog(BuildContext context, {Broker? broker}) {
  return showDialog<Broker>(
    context: context,
    builder: (_) => _BrokerDialog(broker: broker),
  );
}

class _BrokerDialog extends StatefulWidget {
  const _BrokerDialog({this.broker});

  final Broker? broker;

  @override
  State<_BrokerDialog> createState() => _BrokerDialogState();
}

class _BrokerDialogState extends State<_BrokerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _commissionCtrl;
  late final TextEditingController _feesCtrl;
  late final TextEditingController _ivaCtrl;

  bool get _isEditing => widget.broker != null;

  @override
  void initState() {
    super.initState();
    final b = widget.broker;
    _nameCtrl = TextEditingController(text: b?.name ?? '');
    _commissionCtrl =
        TextEditingController(text: plainNumber(b?.commissionPct ?? 0));
    _feesCtrl = TextEditingController(text: plainNumber(b?.marketFeesPct ?? 0));
    _ivaCtrl = TextEditingController(text: plainNumber(b?.ivaPct ?? 21));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _commissionCtrl.dispose();
    _feesCtrl.dispose();
    _ivaCtrl.dispose();
    super.dispose();
  }

  String? _pctValidator(String? v) {
    final n = parseNumber(v);
    if (n == null) return 'Ingresá un número.';
    if (n < 0 || n > 100) return 'Entre 0 y 100.';
    return null;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      Broker(
        id: widget.broker?.id,
        name: _nameCtrl.text.trim(),
        commissionPct: parseNumber(_commissionCtrl.text)!,
        marketFeesPct: parseNumber(_feesCtrl.text)!,
        ivaPct: parseNumber(_ivaCtrl.text)!,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEditing ? 'Editar broker' : 'Nuevo broker'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Ingresá el nombre.' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _commissionCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                decoration: const InputDecoration(
                  labelText: 'Comisión del broker',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
                validator: _pctValidator,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _feesCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                decoration: const InputDecoration(
                  labelText: 'Derechos de mercado',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
                validator: _pctValidator,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _ivaCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: kDecimalInput,
                decoration: const InputDecoration(
                  labelText: 'IVA',
                  suffixText: '%',
                  border: OutlineInputBorder(),
                ),
                validator: _pctValidator,
              ),
              const SizedBox(height: 12),
              Text(
                'Costo = (comisión + derechos) × monto × (1 + IVA). '
                'El IVA se aplica sobre la comisión y los derechos.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}
