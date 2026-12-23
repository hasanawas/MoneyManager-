import 'package:wallet_wise/data/database.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/native_database.dart';
import 'package:wallet_wise/data/store.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

MoneyStore newStore({DateTime? today, MoneyDatabase? db}) => MoneyStore(
  db ?? openMoneyInMemory(),
  clock: () => today ?? d(2026, 12, 23),
);

var _n = 0;
Tx tx(
  TxKind kind,
  int amount,
  String from,
  DateTime date, {
  String? to,
  String? category,
  String? card,
  String payee = '',
}) => Tx(
  id: 't${_n++}',
  kind: kind,
  amount: amount,
  accountId: from,
  toAccountId: to,
  cardId: card,
  categoryId: category,
  date: date,
  payee: payee,
  createdAt: _n,
);

const bank = Account(
  id: 'bank',
  name: 'Bank',
  type: AccountType.bank,
  openingBalance: 100000,
);
const card = Account(
  id: 'card',
  name: 'Visa',
  type: AccountType.creditCard,
  creditLimit: 500000,
  statementDay: 15,
  dueDay: 5,
);
const debit = Account(
  id: 'debit',
  name: 'Bank debit',
  type: AccountType.debitCard,
  linkedAccountId: 'bank',
);
