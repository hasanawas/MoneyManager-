import '../data/models.dart';
import '../data/store.dart';

/// Fills an empty store with a made-up person's last six months.
void addSampleData(MoneyStore store) {
  var n = 0;
  void add(
    TxKind kind,
    int amount,
    String from,
    DateTime date, {
    String? to,
    String? card,
    String? category,
    String payee = '',
    Repeat? repeat,
  }) {
    if (date.isAfter(store.today)) return;
    n++;
    store.saveTransaction(
      Tx(
        id: 'sample-$n',
        kind: kind,
        amount: amount,
        accountId: from,
        toAccountId: to,
        cardId: card,
        categoryId: category,
        date: date,
        payee: payee,
        createdAt: n,
      ),
      repeat: repeat,
    );
  }

  store
    ..setSetting('currency', 'LKR')
    ..setSetting('onboarded', '1');
  for (final a in const [
    Account(
      id: 'bank',
      name: 'Everyday account',
      type: AccountType.bank,
      last4: '4821',
      openingBalance: 18450000,
    ),
    Account(
      id: 'savings',
      name: 'Rainy day',
      type: AccountType.savings,
      openingBalance: 42000000,
      style: 1,
    ),
    Account(
      id: 'cash',
      name: 'Wallet cash',
      type: AccountType.cash,
      openingBalance: 1250000,
      style: 2,
    ),
    Account(
      id: 'card',
      name: 'Credit card',
      type: AccountType.creditCard,
      last4: '9034',
      creditLimit: 50000000,
      statementDay: 15,
      dueDay: 5,
    ),
    Account(
      id: 'debit',
      name: 'Debit card',
      type: AccountType.debitCard,
      last4: '1177',
      linkedAccountId: 'bank',
      style: 3,
    ),
  ]) {
    store.saveAccount(a);
  }

  final today = store.today;
  for (var back = 5; back >= 0; back--) {
    DateTime on(int day) => DateTime(today.year, today.month - back, day);
    final last = back == 0;
    add(
      TxKind.income,
      24000000 - back * 400000,
      'bank',
      on(1),
      category: 'salary',
      payee: 'Monthly salary',
      repeat: last ? Repeat.monthly : null,
    );
    add(
      TxKind.expense,
      6500000,
      'bank',
      on(1),
      category: 'home',
      payee: 'Rent',
      repeat: last ? Repeat.monthly : null,
    );
    add(
      TxKind.expense,
      1450000 + back * 90000,
      'card',
      on(4),
      category: 'groceries',
      payee: 'Supermarket',
    );
    add(
      TxKind.expense,
      420000,
      'bank',
      on(6),
      category: 'phone',
      payee: 'Internet bill',
    );
    if (!last) add(TxKind.transfer, 3000000, 'bank', on(7), to: 'card');
    add(
      TxKind.expense,
      380000 + back * 55000,
      'bank',
      on(9),
      category: 'transport',
      card: 'debit',
      payee: 'Fuel',
    );
    add(
      TxKind.expense,
      640000 - back * 40000,
      'card',
      on(12),
      category: 'eating-out',
      payee: 'Family dinner',
    );
    add(
      TxKind.expense,
      890000 + back * 70000,
      'card',
      on(18),
      category: 'groceries',
      payee: 'Supermarket',
    );
    add(TxKind.transfer, 2000000, 'bank', on(20), to: 'savings');
    add(
      TxKind.expense,
      1150000 - back * 120000,
      'card',
      on(22),
      category: 'shopping',
      payee: 'Clothes',
    );
  }
  add(
    TxKind.expense,
    195000,
    'cash',
    today,
    category: 'eating-out',
    payee: 'Lunch',
  );
  store
    ..setBudget('groceries', 2500000)
    ..setBudget('eating-out', 800000)
    ..setBudget('transport', 1500000);
}
