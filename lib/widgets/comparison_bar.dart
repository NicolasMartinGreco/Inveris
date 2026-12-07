import 'package:flutter/material.dart';

import '../prices/comparison_store.dart';
import '../prices/price_service.dart';

/// Barra del Home: check para comparar con otra acción y selector de la
/// acción de referencia. Si el check está activo, siempre hay una elegida.
class ComparisonBar extends StatelessWidget {
  const ComparisonBar({super.key});

  @override
  Widget build(BuildContext context) {
    final store = ComparisonStore.instance;
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store.settings;

        final String subtitle;
        if (s.selected == null) {
          subtitle = 'Elegí una acción de referencia';
        } else if (s.active) {
          subtitle = 'Cada compra se mide contra ${s.selected}';
        } else {
          subtitle = 'Referencia: ${s.selected} (desactivada)';
        }

        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Row(
              children: [
                Switch(
                  value: s.active,
                  onChanged: (value) {
                    if (value && s.selected == null) {
                      // No se puede activar sin una acción elegida.
                      showReferencePicker(context, enableOnPick: true);
                    } else {
                      store.setEnabled(value);
                    }
                  },
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Comparar con otra acción',
                        style: textTheme.titleSmall,
                      ),
                      Text(
                        subtitle,
                        style: textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => showReferencePicker(context),
                  child: Text(s.selected ?? 'Elegir'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Lista de acciones de referencia: elegir una, agregar o quitar.
/// [enableOnPick] activa el check al elegir (cuando se abrió desde el switch).
Future<void> showReferencePicker(
  BuildContext context, {
  bool enableOnPick = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ReferencePickerSheet(enableOnPick: enableOnPick),
  );
}

class _ReferencePickerSheet extends StatefulWidget {
  const _ReferencePickerSheet({required this.enableOnPick});

  final bool enableOnPick;

  @override
  State<_ReferencePickerSheet> createState() => _ReferencePickerSheetState();
}

class _ReferencePickerSheetState extends State<_ReferencePickerSheet> {
  final _ctrl = TextEditingController();
  final _store = ComparisonStore.instance;
  bool _adding = false;
  String? _error;

  static final RegExp _tickerRegex = RegExp(r'^[A-Z0-9.\-]{1,12}$');

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _pick(String ticker) async {
    await _store.select(ticker, enable: widget.enableOnPick);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _add() async {
    final ticker = _ctrl.text.trim().toUpperCase();
    if (!_tickerRegex.hasMatch(ticker)) {
      setState(() => _error = 'Escribí un ticker válido (ej.: AMD).');
      return;
    }
    if (_store.settings.tickers.contains(ticker)) {
      await _pick(ticker);
      return;
    }

    setState(() {
      _adding = true;
      _error = null;
    });

    // Se verifica que exista antes de guardarlo en la lista.
    try {
      await PriceService.instance.usQuote(ticker);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _adding = false;
        _error = 'No encontramos "$ticker" en EE.UU. '
            'Revisá el ticker o tu conexión.';
      });
      return;
    }

    await _store.addAndSelect(ticker, enable: widget.enableOnPick);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) {
            final s = _store.settings;

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Acción de referencia', style: textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Cada compra se compara con lo que habría rendido esta '
                    'acción desde la fecha en que compraste.',
                    style: textTheme.bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          enabled: !_adding,
                          textCapitalization: TextCapitalization.characters,
                          autocorrect: false,
                          onSubmitted: (_) => _add(),
                          decoration: InputDecoration(
                            labelText: 'Agregar ticker de EE.UU.',
                            hintText: 'Ej.: AMD',
                            errorText: _error,
                            errorMaxLines: 2,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: FilledButton(
                          onPressed: _adding ? null : _add,
                          child: _adding
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Text('Agregar'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (s.tickers.isEmpty)
                    Text(
                      'Todavía no agregaste ninguna acción.',
                      style: textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    )
                  else
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final t in s.tickers)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                t == s.selected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: t == s.selected ? scheme.primary : null,
                              ),
                              title: Text(
                                t,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              onTap: () => _pick(t),
                              trailing: IconButton(
                                tooltip: 'Quitar de la lista',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () => _store.removeTicker(t),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
