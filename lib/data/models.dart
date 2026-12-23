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
  adjustment('Balance update');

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
  });

  final String id;
  final TxKind kind;

  /// Always positive, except for adjustments, which carry their sign.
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
  );

  /// How much this changes the balance of [account].
  int effectOn(String account) => switch (kind) {
    TxKind.expense => account == accountId ? -amount : 0,
    TxKind.income || TxKind.adjustment => account == accountId ? amount : 0,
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
  );
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.income,
    required this.icon,
    this.color,
  });

  final String id;
  final String name;
  final bool income;
  final String icon;

  /// The name of a color, or null to follow the app's own.
  final String? color;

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
  };

  factory Category.fromMap(Map<String, Object?> m) => Category(
    id: m['id'] as String,
    name: m['name'] as String,
    income: m['income'] == 1,
    icon: m['icon'] as String,
    color: m['color'] as String?,
  );

  static const defaults = [
    Category(id: 'groceries', name: 'Groceries', income: false, icon: 'cart'),
    Category(id: 'eating-out', name: 'Eating out', income: false, icon: 'food'),
    Category(id: 'transport', name: 'Transport', income: false, icon: 'car'),
    Category(id: 'home', name: 'Rent & home', income: false, icon: 'home'),
    Category(id: 'bills', name: 'Bills', income: false, icon: 'bill'),
    Category(
      id: 'phone',
      name: 'Phone & internet',
      income: false,
      icon: 'phone',
    ),
    Category(id: 'health', name: 'Health', income: false, icon: 'health'),
    Category(id: 'shopping', name: 'Shopping', income: false, icon: 'bag'),
    Category(id: 'fun', name: 'Entertainment', income: false, icon: 'fun'),
    Category(id: 'education', name: 'Education', income: false, icon: 'school'),
    Category(id: 'family', name: 'Family', income: false, icon: 'family'),
    Category(id: 'travel', name: 'Travel', income: false, icon: 'travel'),
    Category(id: 'giving', name: 'Gifts & giving', income: false, icon: 'gift'),
    Category(id: 'fees', name: 'Bank fees', income: false, icon: 'bank'),
    Category(id: otherExpense, name: 'Other', income: false, icon: 'other'),
    Category(id: 'salary', name: 'Salary', income: true, icon: 'work'),
    Category(id: 'business', name: 'Business', income: true, icon: 'store'),
    Category(id: 'interest', name: 'Interest', income: true, icon: 'savings'),
    Category(id: 'refund', name: 'Refunds', income: true, icon: 'refund'),
    Category(id: 'gift-in', name: 'Gifts', income: true, icon: 'gift'),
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
      ..remove('original_currency'),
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
