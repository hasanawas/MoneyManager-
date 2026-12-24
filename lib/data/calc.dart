import '../core/dates.dart';
import 'models.dart';

/// The money rules, kept free of storage and screens so they can be tested.

int balanceOf(Account a, Iterable<Tx> txs, {DateTime? upTo}) {
  var sum = a.openingBalance;
  for (final t in txs) {
    if (upTo != null && t.date.isAfter(upTo)) continue;
    sum += t.effectOn(a.id);
  }
  return sum;
}

class MoneyFlow {
  const MoneyFlow(this.income, this.expense);
  final int income;
  final int expense;
  int get net => income - expense;
}

/// Transfers (card payments included) and balance updates count as neither.
MoneyFlow flowIn(Iterable<Tx> txs, Period period) {
  var income = 0, expense = 0;
  for (final t in txs) {
    if (!period.contains(t.date)) continue;
    if (t.kind == TxKind.income) income += t.amount;
    if (t.kind == TxKind.expense) expense += t.amount;
  }
  return MoneyFlow(income, expense);
}

/// Category id to amount spent, largest first. Subcategories count towards the
/// category in [parents], if they have one there.
Map<String, int> spendingByCategory(
  Iterable<Tx> txs,
  Period period, {
  Map<String, String> parents = const {},
}) {
  final sums = <String, int>{};
  for (final t in txs) {
    if (t.kind != TxKind.expense || !period.contains(t.date)) continue;
    final own = t.categoryId ?? Category.otherExpense;
    final id = parents[own] ?? own;
    sums[id] = (sums[id] ?? 0) + t.amount;
  }
  final entries = sums.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return Map.fromEntries(entries);
}

class CardStatus {
  const CardStatus({
    required this.owed,
    required this.available,
    required this.unbilled,
    this.statementDate,
    this.dueDate,
    this.due = 0,
  });

  /// Everything owed now. Negative if the card is overpaid.
  final int owed;
  final int? available;

  /// Spent since the last statement.
  final int unbilled;
  final DateTime? statementDate;
  final DateTime? dueDate;

  /// What is still to pay from the last statement.
  final int due;

  bool overdue(DateTime today) =>
      due > 0 && dueDate != null && today.isAfter(dueDate!);
}

/// A statement covers everything up to and including its statement day, so it
/// is closed from the day after. What was owed when the card was added counts
/// as already billed.
CardStatus cardStatus(Account card, Iterable<Tx> txs, DateTime today) {
  final owed = -balanceOf(card, txs);
  final available = card.creditLimit == null ? null : card.creditLimit! - owed;
  if (card.statementDay == null) {
    return CardStatus(owed: owed, available: available, unbilled: 0);
  }

  var statement = clampedDay(today.year, today.month, card.statementDay!);
  if (!statement.isBefore(today)) {
    statement = clampedDay(today.year, today.month - 1, card.statementDay!);
  }

  var billed = -card.openingBalance, credits = 0, unbilled = 0;
  for (final t in txs) {
    final effect = t.effectOn(card.id);
    if (!t.date.isAfter(statement)) {
      billed -= effect;
    } else if (effect > 0) {
      credits += effect;
    } else {
      unbilled -= effect;
    }
  }
  final due = billed - credits;

  DateTime? dueDate;
  if (card.dueDay != null) {
    dueDate = clampedDay(statement.year, statement.month, card.dueDay!);
    if (!dueDate.isAfter(statement)) {
      dueDate = clampedDay(statement.year, statement.month + 1, card.dueDay!);
    }
  }
  return CardStatus(
    owed: owed,
    available: available,
    unbilled: unbilled,
    statementDate: statement,
    dueDate: dueDate,
    due: due > 0 ? due : 0,
  );
}
