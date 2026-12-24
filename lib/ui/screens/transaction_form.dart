import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/category_picker.dart';
import '../widgets/tx_tile.dart';
import 'reminders.dart';

class TransactionForm extends StatefulWidget {
  const TransactionForm({
    super.key,
    this.existing,
    this.kind = TxKind.expense,
    this.account,
    this.toAccount,
    this.amount,
  });

  final Tx? existing;
  final TxKind kind;
  final Account? account;
  final Account? toAccount;
  final int? amount;

  @override
  State<TransactionForm> createState() => _TransactionFormState();
}

class _TransactionFormState extends State<TransactionForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _fee = TextEditingController();
  final _payee = TextEditingController();
  final _note = TextEditingController();

  late TxKind _kind;
  Account? _from;
  Account? _to;
  String? _category;
  late DateTime _date;
  Repeat? _repeat;
  bool _tried = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    final store = Money.read(context);
    final t = widget.existing;
    _kind = t?.kind ?? widget.kind;
    _date = t?.date ?? store.today;
    if (t != null) {
      _from = store.account(t.cardId ?? t.accountId);
      _to = store.account(t.toAccountId);
      _category = t.categoryId;
      _payee.text = t.payee;
      _note.text = t.note;
    } else {
      _from =
          widget.account ??
          (widget.toAccount == null
              ? store.lastUsedAccount
              : store.usualPayerOf(widget.toAccount!));
      _to = widget.toAccount;
      _fixFrom(store);
    }
    final amount = t?.amount ?? widget.amount;
    if (amount != null && amount > 0) {
      _amount.text = store.currency.editable(amount);
    }
  }

  @override
  void dispose() {
    for (final c in [_amount, _fee, _payee, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// A debit card can't be one end of a transfer, but its bank account can.
  void _fixFrom(MoneyStore store) {
    if (_kind != TxKind.transfer) return;
    if (_from?.isDebitCard ?? false) {
      _from = store.account(_from!.linkedAccountId);
    }
    if (_from != null && _from!.id == _to?.id) {
      _from = store.moneyAccounts
          .where((a) => a.id != _to!.id && !a.isCredit)
          .firstOrNull;
    }
  }

  void _setKind(TxKind kind) => setState(() {
    if (kind == _kind) return;
    _kind = kind;
    _category = null;
    _fixFrom(Money.read(context));
  });

  bool get _sameAccount =>
      _kind == TxKind.transfer && _to != null && _from?.id == _to?.id;

  Future<void> _save() async {
    setState(() => _tried = true);
    final transfer = _kind == TxKind.transfer;
    final valid = _form.currentState!.validate();
    if (_saved || !valid || _from == null || _sameAccount) return;
    if (transfer && _to == null) return;
    _saved = true;

    final store = Money.read(context);
    final viaCard = _from!.isDebitCard;
    // It may have been deleted while this form was open.
    final category = store.category(_category)?.id;
    final amount = store.currency.parse(_amount.text)!;
    // Once the amount is corrected, what it was before no longer applies.
    final before = widget.existing?.amount == amount ? widget.existing : null;
    final now = DateTime.now().millisecondsSinceEpoch;
    store.saveTransaction(
      Tx(
        id: widget.existing?.id ?? newId(),
        kind: _kind,
        amount: amount,
        originalAmount: before?.originalAmount,
        originalCurrency: before?.originalCurrency,
        accountId: viaCard ? _from!.linkedAccountId! : _from!.id,
        cardId: viaCard ? _from!.id : null,
        toAccountId: transfer ? _to!.id : null,
        categoryId: switch (_kind) {
          TxKind.expense => category ?? Category.otherExpense,
          TxKind.income => category ?? Category.otherIncome,
          _ => null,
        },
        date: _date,
        payee: _payee.text.trim(),
        note: _note.text.trim(),
        createdAt: widget.existing?.createdAt ?? now,
      ),
      fee: transfer ? store.currency.parse(_fee.text) ?? 0 : 0,
      repeat: _repeat,
    );
    if (_repeat != null && _kind != TxKind.income) {
      await offerReminders(context);
      if (!mounted) return;
    }
    Navigator.pop(context);
    notify(context, widget.existing == null ? '${_kind.label} added' : 'Saved');
  }

  Future<void> _pickDate() async {
    final store = Money.read(context);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: store.today,
    );
    if (picked != null) setState(() => _date = dayOf(picked));
  }

  Future<void> _pickRepeat() async {
    final picked = await showModalBottomSheet<(Repeat?,)>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in [null, ...Repeat.values])
              ListTile(
                title: Text(r?.label ?? 'Does not repeat'),
                trailing: r == _repeat ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, (r,)),
              ),
          ],
        ),
      ),
    );
    if (picked != null) setState(() => _repeat = picked.$1);
  }

  Future<void> _pickCategory() async {
    final id = await pickCategory(context, income: _kind == TxKind.income);
    if (id != null && mounted) setState(() => _category = id);
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final existing = widget.existing;
    final transfer = _kind == TxKind.transfer;
    const gap = SizedBox(height: 14);

    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'Add transaction' : 'Edit transaction'),
        actions: [
          if (existing != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () {
                Navigator.pop(context);
                deleteWithUndo(context, existing);
              },
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: [
                    SegmentedButton<TxKind>(
                      showSelectedIcon: false,
                      segments: [
                        for (final k in [
                          TxKind.expense,
                          TxKind.income,
                          TxKind.transfer,
                        ])
                          ButtonSegment(value: k, label: Text(k.label)),
                      ],
                      selected: {_kind},
                      onSelectionChanged: (s) => _setKind(s.first),
                    ),
                    const SizedBox(height: 18),
                    AmountField(
                      controller: _amount,
                      label: 'Amount',
                      helper: switch (existing) {
                        Tx(:final originalAmount?, :final originalCurrency?) =>
                          'Was ${Currency.byCode(originalCurrency).format(originalAmount)}',
                        _ => null,
                      },
                      large: true,
                      autofocus: existing == null && widget.amount == null,
                    ),
                    gap,
                    PickerField(
                      label: switch (_kind) {
                        TxKind.expense => 'Paid with',
                        TxKind.income => 'Received in',
                        _ => 'From',
                      },
                      value: _from == null ? null : accountTitle(_from!),
                      error: _tried && _from == null
                          ? 'Choose an account'
                          : null,
                      onTap: () async {
                        final a = await pickAccount(
                          context,
                          title: transfer
                              ? 'Move money from'
                              : 'Choose an account',
                          where: (a) => !transfer || a.holdsMoney,
                        );
                        if (a != null) setState(() => _from = a);
                      },
                    ),
                    if (transfer) ...[
                      gap,
                      PickerField(
                        label: 'To',
                        value: _to == null ? null : accountTitle(_to!),
                        error: _sameAccount
                            ? 'Choose a different account'
                            : _tried && _to == null
                            ? 'Choose an account'
                            : null,
                        onTap: () async {
                          final a = await pickAccount(
                            context,
                            title: 'Move money to',
                            where: (a) => a.holdsMoney,
                          );
                          if (a != null) setState(() => _to = a);
                        },
                      ),
                    ],
                    gap,
                    PickerField(
                      label: 'Date',
                      value: friendlyDay(_date, store.today),
                      icon: Icons.calendar_today_outlined,
                      onTap: _pickDate,
                    ),
                    if (!transfer) ...[
                      gap,
                      PickerField(
                        label: 'Category (optional)',
                        value: _category == null
                            ? null
                            : store.categoryName(_category),
                        icon: Icons.sell_outlined,
                        onTap: _pickCategory,
                      ),
                    ],
                    gap,
                    if (transfer && existing == null) ...[
                      AmountField(
                        controller: _fee,
                        label: 'Bank fee (optional)',
                        required: false,
                      ),
                      gap,
                    ],
                    TextFormField(
                      controller: _payee,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 80,
                      buildCounter: _noCounter,
                      decoration: InputDecoration(
                        labelText: switch (_kind) {
                          TxKind.expense => 'Shop or person (optional)',
                          TxKind.income => 'From whom (optional)',
                          _ => 'Label (optional)',
                        },
                      ),
                    ),
                    gap,
                    TextFormField(
                      controller: _note,
                      textCapitalization: TextCapitalization.sentences,
                      maxLength: 500,
                      buildCounter: _noCounter,
                      maxLines: null,
                      decoration: const InputDecoration(
                        labelText: 'Note (optional)',
                      ),
                    ),
                    if (existing == null) ...[
                      gap,
                      PickerField(
                        label: 'Repeat',
                        value: _repeat?.label ?? 'Does not repeat',
                        icon: Icons.repeat,
                        onTap: _pickRepeat,
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: ActionButton(
                  label: existing == null
                      ? 'Add ${_kind.label.toLowerCase()}'
                      : 'Save',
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

Widget? _noCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  int? maxLength,
}) => null;
