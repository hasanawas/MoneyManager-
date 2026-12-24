import '../core/dates.dart';

enum AccountType {
  bank('Bank account'),
  savings('Savings'),
  cash('Cash'),
  creditCard('Credit card'),
  debitCard('Debit card'),
  wallet('Digital wallet'),
  other('Other');

  const AccountType(this.label);
  final String label;
}

class Account {
  const Account({
    required this.id,
    required this.name,
    required this.type,
    this.customType = '',
    this.last4 = '',
    this.openingBalance = 0,
    this.creditLimit,
    this.statementDay,
    this.dueDay,
    this.linkedAccountId,
    this.style = 0,
    this.archived = false,
  });

  final String id;
  final String name;
  final AccountType type;

  /// The person's own name for the kind of account, when [type] is other.
  final String customType;
  final String last4;

  /// Negative when money is owed, as on a credit card.
  final int openingBalance;
  final int? creditLimit;
  final int? statementDay;
  final int? dueDay;

  /// Debit cards hold no money of their own: they spend from this account.
  final String? linkedAccountId;
  final int style;
  final bool archived;

  String get typeLabel => customType.isEmpty ? type.label : customType;
  bool get isCredit => type == AccountType.creditCard;
  bool get isDebitCard => type == AccountType.debitCard;
  bool get holdsMoney => !isDebitCard;

  Account copyWith({bool? archived}) => Account(
    id: id,
    name: name,
    type: type,
    customType: customType,
    last4: last4,
    openingBalance: openingBalance,
    creditLimit: creditLimit,
    statementDay: statementDay,
    dueDay: dueDay,
    linkedAccountId: linkedAccountId,
    style: style,
    archived: archived ?? this.archived,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'type': type.name,
    'custom_type': customType,
    'last4': last4,
    'opening_balance': openingBalance,
    'credit_limit': creditLimit,
    'statement_day': statementDay,
    'due_day': dueDay,
    'linked_account_id': linkedAccountId,
    'style': style,
    'archived': archived ? 1 : 0,
  };

  factory Account.fromMap(Map<String, Object?> m) => Account(
    id: m['id'] as String,
    name: m['name'] as String,
    type: AccountType.values.byName(m['type'] as String),
    customType: m['custom_type'] as String,
    last4: m['last4'] as String,
    openingBalance: m['opening_balance'] as int,
    creditLimit: m['credit_limit'] as int?,
    statementDay: m['statement_day'] as int?,
    dueDay: m['due_day'] as int?,
    linkedAccountId: m['linked_account_id'] as String?,
    style: m['style'] as int,
    archived: m['archived'] == 1,
  );
}

enum TxKind {
  expense('Expense'),
  income('Income'),
  transfer('Transfer'),

  /// Corrects a balance to match the bank. Never counts as income or spending.
  adjustment('Balance update'),

  /// Money lent, borrowed or paid back. Never counts as income or spending.
  loan('Lent or borrowed');

  const TxKind(this.label);
  final String label;
}

class Tx {
  const Tx({
    required this.id,
    required this.kind,
    required this.amount,
    required this.accountId,
    required this.date,
    required this.createdAt,
    this.toAccountId,
    this.cardId,
    this.categoryId,
    this.payee = '',
    this.note = '',
    this.originalAmount,
    this.originalCurrency,
    this.loanId,
  });

  final String id;
  final TxKind kind;

  /// Always positive, except for adjustments and loans, which carry their sign.
  final int amount;
  final String accountId;
  final String? toAccountId;

  /// The debit card used, when the money left through one.
  final String? cardId;
  final String? categoryId;
  final DateTime date;
  final String payee;
  final String note;
  final int createdAt;

  /// What it was before the currency changed, when the person chose to keep
  /// showing that. [amount] is always in today's currency.
  final int? originalAmount;
  final String? originalCurrency;

  /// The loan this is a part of, when [kind] is loan.
  final String? loanId;

  Tx worth(int amount, {int? originalAmount, String? originalCurrency}) => Tx(
    id: id,
    kind: kind,
    amount: amount,
    accountId: accountId,
    toAccountId: toAccountId,
    cardId: cardId,
    categoryId: categoryId,
    date: date,
    payee: payee,
    note: note,
    createdAt: createdAt,
    originalAmount: originalAmount,
    originalCurrency: originalCurrency,
    loanId: loanId,
  );

  /// How much this changes the balance of [account].
  int effectOn(String account) => switch (kind) {
    TxKind.expense => account == accountId ? -amount : 0,
    TxKind.income ||
    TxKind.adjustment ||
    TxKind.loan => account == accountId ? amount : 0,
    TxKind.transfer =>
      (account == toAccountId ? amount : 0) -
          (account == accountId ? amount : 0),
  };

  bool touches(String id) =>
      accountId == id || toAccountId == id || cardId == id;

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'amount': amount,
    'account_id': accountId,
    'to_account_id': toAccountId,
    'card_id': cardId,
    'category_id': categoryId,
    'date': isoDay(date),
    'payee': payee,
    'note': note,
    'created_at': createdAt,
    'original_amount': originalAmount,
    'original_currency': originalCurrency,
    'loan_id': loanId,
  };

  factory Tx.fromMap(Map<String, Object?> m) => Tx(
    id: m['id'] as String,
    kind: TxKind.values.byName(m['kind'] as String),
    amount: m['amount'] as int,
    accountId: m['account_id'] as String,
    toAccountId: m['to_account_id'] as String?,
    cardId: m['card_id'] as String?,
    categoryId: m['category_id'] as String?,
    date: parseDay(m['date'] as String),
    payee: m['payee'] as String,
    note: m['note'] as String,
    createdAt: m['created_at'] as int,
    originalAmount: m['original_amount'] as int?,
    originalCurrency: m['original_currency'] as String?,
    loanId: m['loan_id'] as String?,
  );
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.income,
    required this.icon,
    this.color,
    this.parentId,
  });

  final String id;
  final String name;
  final bool income;
  final String icon;

  /// The name of a color, or null to follow the app's own.
  final String? color;

  /// The category this one is a part of. Only one level deep.
  final String? parentId;

  /// Where transactions go when their category is deleted.
  bool get isFallback => id == otherExpense || id == otherIncome;
  static const otherExpense = 'other-expense';
  static const otherIncome = 'other-income';

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'income': income ? 1 : 0,
    'icon': icon,
    'color': color,
    'parent_id': parentId,
  };

  factory Category.fromMap(Map<String, Object?> m) => Category(
    id: m['id'] as String,
    name: m['name'] as String,
    income: m['income'] == 1,
    icon: m['icon'] as String,
    color: m['color'] as String?,
    parentId: m['parent_id'] as String?,
  );

  /// What earlier versions of the app put there for everyone.
  static const readyMade = {
    'groceries': 'Groceries',
    'eating-out': 'Eating out',
    'transport': 'Transport',
    'home': 'Rent & home',
    'bills': 'Bills',
    'phone': 'Phone & internet',
    'health': 'Health',
    'shopping': 'Shopping',
    'fun': 'Entertainment',
    'education': 'Education',
    'family': 'Family',
    'travel': 'Travel',
    'giving': 'Gifts & giving',
    'fees': 'Bank fees',
    'salary': 'Salary',
    'business': 'Business',
    'interest': 'Interest',
    'refund': 'Refunds',
    'gift-in': 'Gifts',
  };

  /// All a new person starts with. The rest they make themselves.
  static const defaults = [
    Category(id: otherExpense, name: 'Other', income: false, icon: 'other'),
    Category(id: otherIncome, name: 'Other', income: true, icon: 'other'),
  ];
}

enum Repeat {
  weekly('Every week'),
  monthly('Every month'),
  yearly('Every year');

  const Repeat(this.label);
  final String label;
}

class Recurring {
  const Recurring({
    required this.id,
    required this.template,
    required this.repeat,
    required this.start,
    required this.done,
    this.paused = false,
  });

  final String id;

  /// The transaction to add each time. Its id, date and createdAt are unused.
  final Tx template;
  final Repeat repeat;
  final DateTime start;

  /// How many occurrences are already recorded, the first being on [start].
  final int done;
  final bool paused;

  /// Counting from [start] keeps "the 31st" on the 31st after a short month.
  DateTime occurrence(int n) => switch (repeat) {
    Repeat.weekly => addDays(start, 7 * n),
    Repeat.monthly => clampedDay(start.year, start.month + n, start.day),
    Repeat.yearly => clampedDay(start.year + n, start.month, start.day),
  };

  DateTime get next => occurrence(done);

  Recurring copyWith({Tx? template, int? done, bool? paused}) => Recurring(
    id: id,
    template: template ?? this.template,
    repeat: repeat,
    start: start,
    done: done ?? this.done,
    paused: paused ?? this.paused,
  );

  Map<String, Object?> toMap() => {
    ...template.toMap()
      ..remove('date')
      ..remove('created_at')
      ..remove('original_amount')
      ..remove('original_currency')
      ..remove('loan_id'),
    'id': id,
    'repeat': repeat.name,
    'start': isoDay(start),
    'done': done,
    'paused': paused ? 1 : 0,
  };

  factory Recurring.fromMap(Map<String, Object?> m) => Recurring(
    id: m['id'] as String,
    template: Tx.fromMap({...m, 'date': m['start'], 'created_at': 0}),
    repeat: Repeat.values.byName(m['repeat'] as String),
    start: parseDay(m['start'] as String),
    done: m['done'] as int,
    paused: m['paused'] == 1,
  );
}

/// Money between the person and someone else. Each payment is a transaction
/// that carries this loan's id.
class Loan {
  const Loan({
    required this.id,
    required this.name,
    required this.lent,
    required this.createdAt,
    this.opening = 0,
    this.due,
    this.note = '',
    this.settled = false,
  });

  final String id;

  /// Who it's with.
  final String name;

  /// False when the person borrowed.
  final bool lent;

  /// What was already owed when it was added, which no account shows. Positive
  /// when they owe the person.
  final int opening;
  final DateTime? due;
  final String note;

  /// Closed by the person, whatever is left of it.
  final bool settled;
  final int createdAt;

  Loan copyWith({int? opening, bool? settled}) => Loan(
    id: id,
    name: name,
    lent: lent,
    createdAt: createdAt,
    opening: opening ?? this.opening,
    due: due,
    note: note,
    settled: settled ?? this.settled,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'lent': lent ? 1 : 0,
    'opening': opening,
    'due': due == null ? null : isoDay(due!),
    'note': note,
    'settled': settled ? 1 : 0,
    'created_at': createdAt,
  };

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
    id: m['id'] as String,
    name: m['name'] as String,
    lent: m['lent'] == 1,
    opening: m['opening'] as int,
    due: switch (m['due']) {
      final String s => parseDay(s),
      _ => null,
    },
    note: m['note'] as String,
    settled: m['settled'] == 1,
    createdAt: m['created_at'] as int,
  );
}

/// Something to save for. It only keeps count: the money stays in whatever
/// account it's in.
class Goal {
  const Goal({
    required this.id,
    required this.name,
    required this.target,
    required this.createdAt,
    this.due,
  });

  final String id;
  final String name;
  final int target;
  final DateTime? due;
  final int createdAt;

  Goal worth(int target) =>
      Goal(id: id, name: name, target: target, createdAt: createdAt, due: due);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'target': target,
    'due': due == null ? null : isoDay(due!),
    'created_at': createdAt,
  };

  factory Goal.fromMap(Map<String, Object?> m) => Goal(
    id: m['id'] as String,
    name: m['name'] as String,
    target: m['target'] as int,
    due: switch (m['due']) {
      final String s => parseDay(s),
      _ => null,
    },
    createdAt: m['created_at'] as int,
  );
}

/// Money put towards a goal, or taken out when [amount] is negative.
class GoalEntry {
  const GoalEntry({
    required this.id,
    required this.goalId,
    required this.amount,
    required this.date,
    required this.createdAt,
  });

  final String id;
  final String goalId;
  final int amount;
  final DateTime date;
  final int createdAt;

  GoalEntry worth(int amount) => GoalEntry(
    id: id,
    goalId: goalId,
    amount: amount,
    date: date,
    createdAt: createdAt,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'goal_id': goalId,
    'amount': amount,
    'date': isoDay(date),
    'created_at': createdAt,
  };

  factory GoalEntry.fromMap(Map<String, Object?> m) => GoalEntry(
    id: m['id'] as String,
    goalId: m['goal_id'] as String,
    amount: m['amount'] as int,
    date: parseDay(m['date'] as String),
    createdAt: m['created_at'] as int,
  );
}
