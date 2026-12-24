import '../data/models.dart';
import '../data/store.dart';

/// What the made-up person sorts their money into.
const sampleCategories = [
  Category(id: 'groceries', name: 'Groceries', income: false, icon: 'cart'),
  Category(id: 'eating-out', name: 'Eating out', income: false, icon: 'food'),
  Category(id: 'transport', name: 'Transport', income: false, icon: 'car'),
  Category(id: 'home', name: 'Rent & home', income: false, icon: 'home'),
  Category(id: 'bills', name: 'Bills', income: false, icon: 'bill'),
  Category(id: 'phone', name: 'Phone & internet', income: false, icon: 'phone'),
  Category(id: 'health', name: 'Health', income: false, icon: 'health'),
  Category(id: 'shopping', name: 'Shopping', income: false, icon: 'bag'),
  Category(id: 'fun', name: 'Entertainment', income: false, icon: 'fun'),
  Category(id: 'education', name: 'Education', income: false, icon: 'school'),
  Category(id: 'family', name: 'Family', income: false, icon: 'family'),
  Category(id: 'travel', name: 'Travel', income: false, icon: 'travel'),
  Category(id: 'giving', name: 'Gifts & giving', income: false, icon: 'gift'),
  Category(id: 'fees', name: 'Bank fees', income: false, icon: 'bank'),
  Category(id: 'salary', name: 'Salary', income: true, icon: 'work'),
  Category(id: 'business', name: 'Business', income: true, icon: 'store'),
  Category(id: 'interest', name: 'Interest', income: true, icon: 'savings'),
  Category(id: 'refund', name: 'Refunds', income: true, icon: 'refund'),
  Category(id: 'gift-in', name: 'Gifts', income: true, icon: 'gift'),
];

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
  sampleCategories.forEach(store.saveCategory);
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
    ..setBudget('transport', 1500000)
    ..saveGoal(
      Goal(
        id: 'laptop',
        name: 'New laptop',
        target: 35000000,
        createdAt: 1,
        due: DateTime(today.year, today.month + 6),
      ),
    )
    ..addToGoal('laptop', 12000000)
    ..saveLoan(
      Loan(
        id: 'nimal',
        name: 'Nimal',
        lent: true,
        opening: 1500000,
        createdAt: 1,
        due: DateTime(today.year, today.month, today.day + 7),
      ),
    );
}
