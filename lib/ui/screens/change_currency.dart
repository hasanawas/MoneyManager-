import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _Way {
  convert('Convert everything'),
  keepOld('Only new transactions'),
  symbol('Change the symbol only');

  const _Way(this.label);
  final String label;

  String about(Currency from, Currency to) => switch (this) {
    convert =>
      'Balances, budgets and every transaction change to ${to.code} at your rate.',
    keepOld =>
      'Old transactions keep showing ${from.code}. Balances, budgets and totals '
          'change to ${to.code} at your rate.',
    symbol =>
      'All numbers stay as they are. For when the wrong currency was picked at '
          'the start.',
  };
}

/// Asks what should happen to the amounts already in the app.
class ChangeCurrency extends StatefulWidget {
  const ChangeCurrency(this.to, {super.key});

  final Currency to;

  @override
  State<ChangeCurrency> createState() => _ChangeCurrencyState();
}

class _ChangeCurrencyState extends State<ChangeCurrency> {
  final _rate = TextEditingController();
  _Way _way = _Way.convert;

  /// Whether the rate typed is for one unit of the old currency.
  bool _perOld = false;
  bool _tried = false;

  @override
  void dispose() {
    _rate.dispose();
    super.dispose();
  }

  /// New money for one unit of old money. Null until a usable rate is typed.
  double? get _factor {
    if (_way == _Way.symbol) return 1;
    final typed = double.tryParse(_rate.text.replaceAll(',', ''));
    if (typed == null || !typed.isFinite || typed <= 0) return null;
    return _perOld ? typed : 1 / typed;
  }

  void _save() {
    final factor = _factor;
    if (factor == null) return setState(() => _tried = true);
    final store = Money.read(context);
    final before = store.export();
    store.changeCurrency(
      widget.to,
      rate: factor,
      keepOriginals: _way == _Way.keepOld,
    );
    Navigator.pop(context);
    notify(
      context,
      'Currency changed to ${widget.to.code}',
      undo: () => store.import(before),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final from = store.currency, to = widget.to;
    final factor = _factor;
    final quiet = TextStyle(color: context.shades.quiet);
    final (one, other) = _perOld ? (from, to) : (to, from);

    return Scaffold(
      appBar: AppBar(title: Text('Change ${from.code} to ${to.code}')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  Text(
                    'What should happen to your money so far?',
                    style: quiet,
                  ),
                  const SizedBox(height: 12),
                  RadioGroup<_Way>(
                    groupValue: _way,
                    onChanged: (w) => setState(() => _way = w!),
                    child: Column(
                      children: [
                        for (final w in _Way.values)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Panel(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: RadioListTile(
                                value: w,
                                title: Text(
                                  w.label,
                                  style: context.text.titleMedium,
                                ),
                                subtitle: Text(w.about(from, to), style: quiet),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (_way != _Way.symbol) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _rate,
                      onChanged: (_) => setState(() {}),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      ],
                      decoration: InputDecoration(
                        labelText: '1 ${one.code} in ${other.code}',
                        helperText:
                            'The app works offline, so look up today’s rate.',
                        helperMaxLines: 2,
                        errorText: _tried && factor == null
                            ? 'Enter a rate such as 300'
                            : null,
                        suffixIcon: IconButton(
                          tooltip: 'Swap the two currencies',
                          icon: const Icon(Icons.swap_vert),
                          onPressed: () => setState(() => _perOld = !_perOld),
                        ),
                      ),
                    ),
                  ],
                  if (factor != null && !store.hideAmounts) ...[
                    const SizedBox(height: 16),
                    Text('Your total', style: quiet),
                    Text(
                      '${from.format(store.netPosition)} becomes '
                      '${to.format(from.convert(store.netPosition, to, factor))}',
                      style: context.text.titleMedium,
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: ActionButton(label: 'Change currency', onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}
