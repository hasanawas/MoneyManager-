import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/tx_tile.dart';
import 'overview.dart' show dueText;
import 'reminders.dart';

/// Both totals, leading to the page with every loan.
class LoanSummary extends StatelessWidget {
  const LoanSummary({super.key});

  @override
  Widget build(BuildContext context) => Panel(
    onTap: () => open<void>(context, const Loans()),
    child: const Row(
      children: [
        Expanded(child: _Totals()),
        Icon(Icons.chevron_right),
      ],
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals();

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    Widget side(String label, int amount) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: context.shades.quiet)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Amount(amount, style: context.text.titleLarge),
          ),
        ],
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 12,
      children: [
        side('Owed to you', store.owedToYou),
        side('You owe', store.youBorrowed),
      ],
    );
  }
}

/// Who owes the person, and whom they owe.
class Loans extends StatelessWidget {
  const Loans({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final toYou = store.loans.where((l) => store.loanBalance(l) > 0);
    final toOthers = store.loans.where((l) => store.loanBalance(l) < 0);
    final done = store.loans.where((l) => !store.isOpen(l));

    return Scaffold(
      appBar: AppBar(title: const Text('Lent and borrowed')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.shades.accent.strong,
        foregroundColor: Brand.midnight,
        shape: const StadiumBorder(),
        icon: const Icon(Icons.add),
        label: const Text('Add'),
        onPressed: () => open<void>(context, const LoanForm()),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          104 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (store.loans.isEmpty)
            const EmptyState(
              icon: Icons.handshake_outlined,
              title: 'Nothing here yet',
              body: 'Note money you lent or borrowed, and each part paid back.',
            )
          else
            const Panel(child: _Totals()),
          for (final (title, loans) in [
            ('They owe you', toYou),
            ('You owe', toOthers),
            ('Settled', done),
          ])
            if (loans.isNotEmpty) ...[
              SectionTitle(title),
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final (i, l) in loans.indexed) ...[
                      if (i > 0) const Divider(indent: 70),
                      LoanTile(l),
                    ],
                  ],
                ),
              ),
            ],
        ],
      ),
    );
  }
}

class LoanTile extends StatelessWidget {
  const LoanTile(this.loan, {super.key});

  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final balance = store.loanBalance(loan);
    final days = loan.due == null || balance == 0
        ? null
        : daysBetween(store.today, loan.due!);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(
        balance == 0
            ? Icons.check
            : (days ?? 0) < 0
            ? Icons.error_outline
            : Icons.handshake_outlined,
      ),
      title: Text(loan.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          balance == 0
              ? 'Settled'
              : balance > 0
              ? 'Owes you'
              : 'You owe',
          if (days != null)
            dueText(
              loan.due!,
              store.today,
            ).replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toLowerCase()),
        ].join(', '),
        style: TextStyle(
          color: days == null || days > 3
              ? context.shades.quiet
              : days < 0
              ? context.shades.alert
              : context.shades.warn,
        ),
      ),
      trailing: balance == 0
          ? null
          : Amount(balance.abs(), style: context.text.titleSmall),
      onTap: () => open<void>(context, LoanDetail(loan.id)),
    );
  }
}

class LoanDetail extends StatelessWidget {
  const LoanDetail(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final loan = store.loan(id);
    // Gone while this page slides away.
    if (loan == null) return const Scaffold();
    final balance = store.loanBalance(loan);
    final payments = store.transactions.where((t) => t.loanId == id).toList();
    final toYou = balance > 0 || (balance == 0 && loan.lent);

    return Scaffold(
      appBar: AppBar(
        title: Text(loan.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => open<void>(context, LoanForm(existing: loan)),
          ),
          PopupMenuButton<VoidCallback>(
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              if (balance != 0 || loan.settled)
                PopupMenuItem(
                  value: () =>
                      store.saveLoan(loan.copyWith(settled: !loan.settled)),
                  child: Text(
                    loan.settled ? 'Open it again' : 'Settle without paying',
                  ),
                ),
              PopupMenuItem(
                value: () async {
                  if (await confirm(
                        context,
                        title: 'Delete this?',
                        body: payments.isEmpty
                            ? 'You can’t undo this.'
                            : 'Its payments also go, and your account balances '
                                  'change back. You can’t undo this.',
                        action: 'Delete',
                      ) &&
                      context.mounted) {
                    Navigator.pop(context);
                    store.deleteLoan(id);
                  }
                },
                child: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  balance == 0
                      ? 'Settled'
                      : toYou
                      ? '${loan.name} owes you'
                      : 'You owe ${loan.name}',
                  style: TextStyle(color: context.shades.quiet),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount(
                    balance.abs(),
                    style: context.text.displaySmall,
                  ),
                ),
                if (loan.due != null && balance != 0)
                  Text(dueText(loan.due!, store.today)),
                if (loan.note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(loan.note),
                ],
                if (loan.opening != 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Started at ${moneyText(context, loan.opening.abs())}, '
                    'before any account here showed it.',
                    style: context.text.bodySmall?.copyWith(
                      color: context.shades.quiet,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!loan.settled) ...[
            const SizedBox(height: 16),
            if (balance != 0)
              ActionButton(
                label: toYou ? 'They paid me' : 'I paid',
                onPressed: () => open<void>(
                  context,
                  LoanPayment(id, moneyIn: toYou, amount: balance.abs()),
                ),
              ),
            TextButton(
              onPressed: () =>
                  open<void>(context, LoanPayment(id, moneyIn: !toYou)),
              child: Text(toYou ? 'Lend more' : 'Borrow more'),
            ),
          ],
          if (payments.isNotEmpty) ...[
            const SectionTitle('Payments'),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, t) in payments.indexed) ...[
                    if (i > 0) const Divider(indent: 16),
                    ListTile(
                      title: Amount(
                        t.amount,
                        plus: true,
                        style: context.text.titleSmall,
                      ),
                      subtitle: Text(
                        '${friendlyDay(t.date, store.today)}, '
                        '${store.account(t.accountId)?.name}',
                        style: TextStyle(color: context.shades.quiet),
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove payment',
                        icon: const Icon(Icons.close),
                        onPressed: () => deleteWithUndo(context, t),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The money and account parts that a new loan and a payment share.
class _MoneyFields extends StatelessWidget {
  const _MoneyFields({
    required this.accountLabel,
    required this.account,
    required this.date,
    required this.onAccount,
    required this.onDate,
    this.error,
  });

  final String accountLabel;
  final Account? account;
  final DateTime date;
  final ValueChanged<Account> onAccount;
  final ValueChanged<DateTime> onDate;
  final String? error;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      PickerField(
        label: accountLabel,
        value: account == null ? null : accountTitle(account!),
        error: error,
        onTap: () async {
          final a = await pickAccount(
            context,
            title: 'Choose an account',
            where: (a) => a.holdsMoney,
          );
          if (a != null) onAccount(a);
        },
      ),
      const SizedBox(height: 14),
      PickerField(
        label: 'Date',
        value: friendlyDay(date, Money.of(context).today),
        icon: Icons.calendar_today_outlined,
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: date,
            firstDate: DateTime(2000),
            lastDate: Money.read(context).today,
          );
          if (picked != null) onDate(dayOf(picked));
        },
      ),
    ],
  );
}

Account? _usualAccount(MoneyStore store) {
  final last = store.lastUsedAccount;
  return last != null && last.isDebitCard
      ? store.account(last.linkedAccountId)
      : last;
}

Tx _payment(Loan loan, Account account, int amount, DateTime date) => Tx(
  id: newId(),
  kind: TxKind.loan,
  amount: amount,
  accountId: account.id,
  date: date,
  payee: loan.name,
  createdAt: DateTime.now().millisecondsSinceEpoch,
  loanId: loan.id,
);

class LoanPayment extends StatefulWidget {
  const LoanPayment(
    this.loanId, {
    super.key,
    required this.moneyIn,
    this.amount,
  });

  final String loanId;
  final bool moneyIn;

  /// What to suggest.
  final int? amount;

  @override
  State<LoanPayment> createState() => _LoanPaymentState();
}

class _LoanPaymentState extends State<LoanPayment> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.amount == null
        ? ''
        : Money.read(context).currency.editable(widget.amount!),
  );
  late Account? _account = _usualAccount(Money.read(context));
  late DateTime _date = Money.read(context).today;
  bool _tried = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    setState(() => _tried = true);
    if (!_form.currentState!.validate() || _account == null) return;
    final store = Money.read(context);
    final amount = store.currency.parse(_amount.text)!;
    store.saveTransaction(
      _payment(
        store.loan(widget.loanId)!,
        _account!,
        widget.moneyIn ? amount : -amount,
        _date,
      ),
    );
    Navigator.pop(context);
    notify(context, 'Payment added');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.moneyIn ? 'Money you got' : 'Money you gave'),
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            AmountField(
              controller: _amount,
              label: 'Amount',
              helper: widget.amount == null
                  ? null
                  : 'Change this if it was only a part.',
              large: true,
            ),
            const SizedBox(height: 14),
            _MoneyFields(
              accountLabel: widget.moneyIn ? 'Received in' : 'Paid from',
              account: _account,
              date: _date,
              error: _tried && _account == null ? 'Choose an account' : null,
              onAccount: (a) => setState(() => _account = a),
              onDate: (d) => setState(() => _date = d),
            ),
            const SizedBox(height: 24),
            ActionButton(label: 'Save', onPressed: _save),
          ],
        ),
      ),
    ),
  );
}

class LoanForm extends StatefulWidget {
  const LoanForm({super.key, this.existing});

  final Loan? existing;

  @override
  State<LoanForm> createState() => _LoanFormState();
}

class _LoanFormState extends State<LoanForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late bool _lent = widget.existing?.lent ?? true;
  late DateTime? _due = widget.existing?.due;
  late Account? _account = _usualAccount(Money.read(context));
  late DateTime _date = Money.read(context).today;

  /// Whether an account here should show the money moving.
  bool _moves = true;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    if (widget.existing case final l?) {
      _name.text = l.name;
      _note.text = l.note;
    }
    if (_account == null) _moves = false;
  }

  @override
  void dispose() {
    for (final c in [_name, _amount, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _tried = true);
    final old = widget.existing;
    if (!_form.currentState!.validate()) return;
    if (old == null && _moves && _account == null) return;
    final store = Money.read(context);
    final amount = old == null ? store.currency.parse(_amount.text)! : 0;
    final signed = _lent ? amount : -amount;
    final loan = Loan(
      id: old?.id ?? newId(),
      name: _name.text.trim(),
      lent: _lent,
      opening: old?.opening ?? (_moves ? 0 : signed),
      due: _due,
      note: _note.text.trim(),
      settled: old?.settled ?? false,
      createdAt: old?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
    );
    store.saveLoan(
      loan,
      first: old == null && _moves
          // Lending takes money out of the account.
          ? _payment(loan, _account!, -signed, _date)
          : null,
    );
    if (_due != null) await offerReminders(context);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    const gap = SizedBox(height: 14);
    return Scaffold(
      appBar: AppBar(
        title: Text(existing == null ? 'Lent or borrowed' : 'Edit'),
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              if (existing == null) ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('I lent')),
                    ButtonSegment(value: false, label: Text('I borrowed')),
                  ],
                  selected: {_lent},
                  onSelectionChanged: (s) => setState(() => _lent = s.first),
                ),
                const SizedBox(height: 18),
                AmountField(controller: _amount, label: 'Amount', large: true),
                gap,
              ],
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: _lent ? 'Lent to' : 'Borrowed from',
                ),
                validator: (s) => s!.trim().isEmpty ? 'Enter a name' : null,
              ),
              gap,
              DueField(
                label: 'Pay back by (optional)',
                value: _due,
                onChanged: (d) => setState(() => _due = d),
              ),
              gap,
              TextFormField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                maxLines: null,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              if (existing == null) ...[
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Change an account balance'),
                  subtitle: Text(
                    _lent
                        ? 'Turn off if the money left before you used this app.'
                        : 'Turn off if you got the money before you used this app.',
                  ),
                  value: _moves,
                  onChanged: (on) => setState(() => _moves = on),
                ),
                if (_moves) ...[
                  gap,
                  _MoneyFields(
                    accountLabel: _lent ? 'Paid from' : 'Received in',
                    account: _account,
                    date: _date,
                    error: _tried && _account == null
                        ? 'Choose an account'
                        : null,
                    onAccount: (a) => setState(() => _account = a),
                    onDate: (d) => setState(() => _date = d),
                  ),
                ],
              ],
              const SizedBox(height: 24),
              ActionButton(
                label: existing == null ? 'Add' : 'Save',
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
