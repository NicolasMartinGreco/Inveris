import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/inputs.dart';

/// Pide el ratio de un CEDEAR. Devuelve el valor o null si se cancela.
Future<double?> showRatioDialog(
  BuildContext context, {
  required String ticker,
  double? suggested,
}) {
  return showDialog<double>(
    context: context,
    builder: (_) => _RatioDialog(ticker: ticker, suggested: suggested),
  );
}

class _RatioDialog extends StatefulWidget {
  const _RatioDialog({required this.ticker, this.suggested});

  final String ticker;
  final double? suggested;

  @override
  State<_RatioDialog> createState() => _RatioDialogState();
}

class _RatioDialogState extends State<_RatioDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.suggested == null ? '' : plainNumber(widget.suggested!),
  );
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _save() {
    final n = parseNumber(_ctrl.text);
    if (n == null || n <= 0) {
      setState(() => _error = 'Ingresá un ratio mayor a 0.');
      return;
    }
    Navigator.of(context).pop(n);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Ratio de ${widget.ticker}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.suggested == null
                ? 'No encontramos este CEDEAR en el listado. Ingresá cuántos '
                    'CEDEARs equivalen a 1 acción original (ej.: 10).'
                : 'Valor sugerido por un listado público (puede estar '
                    'desactualizado). Verificalo antes de guardar.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: kDecimalInput,
            decoration: InputDecoration(
              labelText: 'CEDEARs por acción',
              errorText: _error,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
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
