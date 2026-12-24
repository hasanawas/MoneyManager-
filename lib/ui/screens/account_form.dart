import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'reminders.dart';

class AccountForm extends StatefulWidget {
  const AccountForm({super.key, this.existing});

  final Account? existing;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _custom = TextEditingController();
  final _last4 = TextEditingController();
  final _balance = TextEditingController();
  final _limit = TextEditingController();

  AccountType _type = AccountType.bank;
  int? _statementDay;
  int? _dueDay;
  Account? _linked;
  int _style = 0;
  bool _tried = false;

  bool get _credit => _type == AccountType.creditCard;
  bool get _debit => _type == AccountType.debitCard;

  @override
  void initState() {
    super.initState();
    final store = Money.read(context);
    final a = widget.existing;
    if (a == null) {
      _style = store.accounts.length % Brand.accountStyles.length;
      return;
    }
    _type = a.type;
    _name.text = a.name;
    _custom.text = a.customType;
    _last4.text = a.last4;
    _statementDay = a.statementDay;
    _dueDay = a.dueDay;
    _linked = store.account(a.linkedAccountId);
    _style = a.style;
    if (a.creditLimit != null) {
      _limit.text = store.currency.editable(a.creditLimit!);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _custom, _last4, _balance, _limit]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    if (!_form.currentState!.validate() || (_debit && _linked == null)) return;
    final store = Money.read(context);
    final typed = AmountField.read(store.currency, _balance.text) ?? 0;
    store.saveAccount(
      Account(
        id: widget.existing?.id ?? newId(),
        name: _name.text.trim(),
        type: _type,
        customType: _type == AccountType.other ? _custom.text.trim() : '',
        last4: _last4.text,
        openingBalance:
            widget.existing?.openingBalance ??
            (_debit
                ? 0
                : _credit
                ? -typed
                : typed),
        creditLimit: _credit ? store.currency.parse(_limit.text) : null,
        statementDay: _credit ? _statementDay : null,
        dueDay: _credit ? _dueDay : null,
        linkedAccountId: _debit ? _linked!.id : null,
        style: _style,
        archived: widget.existing?.archived ?? false,
      ),
    );
    if (_credit && _statementDay != null && _dueDay != null) {
      await offerReminders(context);
      if (!mounted) return;
    }
    Navigator.pop(context);
    notify(
      context,
      widget.existing == null ? '${_name.text.trim()} added' : 'Saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    const gap = SizedBox(height: 14);
    return Scaffold(
      appBar: AppBar(title: Text(editing ? 'Edit account' : 'Add an account')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    if (!editing) ...[
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final t in AccountType.values)
                            ChoiceChip(
                              avatar: Icon(
                                accountIcon(t),
                                size: 18,
                                color: context.shades.accentInk,
                              ),
                              showCheckmark: false,
                              label: Text(t.label),
                              selected: t == _type,
                              onSelected: (_) => setState(() => _type = t),
                            ),
                        ],
                      ),
                      gap,
                    ],
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      maxLength: 40,
                      decoration: InputDecoration(
                        counterText: '',
                        labelText: 'Name',
                        hintText: switch (_type) {
                          AccountType.cash => 'Wallet cash',
                          AccountType.creditCard => 'Visa Platinum',
                          AccountType.debitCard => 'Everyday debit card',
                          AccountType.savings => 'Holiday fund',
                          _ => 'Main account',
                        },
                      ),
                      validator: (s) =>
                          s!.trim().isEmpty ? 'Give it a name' : null,
                    ),
                    if (_type == AccountType.other) ...[
                      gap,
                      TextFormField(
                        controller: _custom,
                        textCapitalization: TextCapitalization.sentences,
                        maxLength: 30,
                        decoration: const InputDecoration(
                          counterText: '',
                          labelText: 'Your own type (optional)',
                          hintText: 'Investment, loan to a friend, gift card',
                        ),
                      ),
                    ],
                    if (_debit) ...[
                      gap,
                      PickerField(
                        label: 'Spends from',
                        value: _linked == null ? null : accountTitle(_linked!),
                        error: _tried && _linked == null
                            ? 'Choose the bank account behind this card'
                            : null,
                        onTap: () async {
                          final a = await pickAccount(
                            context,
                            title: 'Which account does it spend from?',
                            where: (a) => a.holdsMoney && !a.isCredit,
                          );
                          if (a != null) setState(() => _linked = a);
                        },
                      ),
                    ],
                    if (!editing && !_debit) ...[
                      gap,
                      AmountField(
                        controller: _balance,
                        label: _credit ? 'What you owe now' : 'Balance now',
                        helper: _credit
                            ? 'Leave empty if you owe nothing.'
                            : null,
                        required: false,
                        signed: !_credit,
                      ),
                    ],
                    if (_credit) ...[
                      gap,
                      AmountField(
                        controller: _limit,
                        label: 'Credit limit (optional)',
                        required: false,
                      ),
                      gap,
                      _DayField(
                        label: 'Statement day (optional)',
                        value: _statementDay,
                        onChanged: (d) => setState(() => _statementDay = d),
                      ),
                      gap,
                      _DayField(
                        label: 'Payment due day (optional)',
                        value: _dueDay,
                        onChanged: (d) => setState(() => _dueDay = d),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'With both days set, the app shows what to pay and by when.',
                        style: context.text.bodySmall?.copyWith(
                          color: context.shades.quiet,
                        ),
                      ),
                    ],
                    if (_type != AccountType.cash) ...[
                      gap,
                      TextFormField(
                        controller: _last4,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          counterText: '',
                          labelText: 'Last 4 digits (optional)',
                          helperText: 'Never enter a full card number.',
                        ),
                      ),
                    ],
                    const SectionTitle('Colour'),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final (i, g) in Brand.accountStyles.indexed)
                          Semantics(
                            button: true,
                            selected: i == _style,
                            label: 'Colour ${i + 1}',
                            child: GestureDetector(
                              onTap: () => setState(() => _style = i),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  gradient: g,
                                  shape: BoxShape.circle,
                                ),
                                child: i == _style
                                    ? const Icon(
                                        Icons.check,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ActionButton(
                  label: editing ? 'Save' : 'Add account',
                  onPressed: _save,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DayField extends StatelessWidget {
  const _DayField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int?>(
    initialValue: value,
    menuMaxHeight: 360,
    isExpanded: true,
    style: context.text.bodyLarge?.copyWith(color: context.shades.ink),
    decoration: InputDecoration(labelText: label),
    items: [
      const DropdownMenuItem(child: Text('Not set')),
      for (var d = 1; d <= 31; d++)
        DropdownMenuItem(value: d, child: Text('Day $d of the month')),
    ],
    onChanged: onChanged,
  );
}
