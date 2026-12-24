import '../core/dates.dart';
import 'calc.dart';
import 'models.dart';
import 'store.dart';

/// What's left after debts at the end of each day, from [from] until today.
List<(DateTime, int)> positionHistory(MoneyStore store, DateTime from) {
  final counted = {for (final a in store.moneyAccounts) a.id};
  var now = store.netPosition;
  var day = store.today;
  final days = <(DateTime, int)>[];
  // Newest first, taking each transaction back out on the way.
  for (final t in store.transactions) {
    while (!day.isBefore(from) && !day.isBefore(t.date)) {
      days.add((day, now));
      day = addDays(day, -1);
    }
    if (day.isBefore(from)) break;
    if (counted.contains(t.accountId)) now -= t.effectOn(t.accountId);
    // Lent money is still the person's own.
    if (t.loanId case final id? when !store.loan(id)!.settled) now += t.amount;
    if (t.toAccountId case final to? when counted.contains(to)) {
      now -= t.effectOn(to);
    }
  }
  while (!day.isBefore(from)) {
    days.add((day, now));
    day = addDays(day, -1);
  }
  return days.reversed.toList();
}

Map<DateTime, int> spendingByDay(Iterable<Tx> txs, Period period) {
  final days = <DateTime, int>{};
  for (final t in txs) {
    if (t.kind != TxKind.expense || !period.contains(t.date)) continue;
    days[t.date] = (days[t.date] ?? 0) + t.amount;
  }
  return days;
}

/// Spent since the start of [period], for each of its days until [until].
List<int> runningSpending(Iterable<Tx> txs, Period period, {DateTime? until}) {
  final byDay = spendingByDay(txs, period);
  var sum = 0;
  return [
    for (
      var day = period.start;
      !day.isAfter(until ?? period.end) && !day.isAfter(period.end);
      day = addDays(day, 1)
    )
      sum += byDay[day] ?? 0,
  ];
}

/// The month before [month], up to the same day of it as [today] is of [month].
Period sameDaysBefore(MoneyStore store, {int back = 0}) {
  final now = store.month(back), before = store.month(back + 1);
  if (back > 0) return before;
  final end = addDays(before.start, daysBetween(now.start, store.today));
  return Period(before.start, end.isAfter(before.end) ? before.end : end);
}

enum Mood { good, watch, plain }

class Insight {
  const Insight(this.mood, this.title, this.body, {this.categoryId});

  final Mood mood;
  final String title, body;

  /// The category it's about, if any.
  final String? categoryId;
}

/// Things worth knowing about this month. [money] writes an amount.
List<Insight> insightsOf(MoneyStore store, String Function(int) money) {
  final txs = store.transactions;
  final month = store.month();
  final before = sameDaysBefore(store);
  final flow = flowIn(txs, month);
  final then = flowIn(txs, before);
  final found = <Insight>[];

  if (then.expense > 0 && flow.expense > 0) {
    final less = then.expense - flow.expense;
    found.add(
      Insight(
        less >= 0 ? Mood.good : Mood.watch,
        less >= 0 ? 'Spending is down' : 'Spending is up',
        less == 0
            ? 'You’ve spent the same as by this day last month.'
            : '${money(less.abs())} ${less > 0 ? 'less' : 'more'} than by this day last month.',
      ),
    );
  }

  if (flow.income > 0) {
    found.add(
      flow.net >= 0
          ? Insight(
              Mood.good,
              'You’ve kept ${(flow.net * 100 / flow.income).floor()}% of your income',
              '${money(flow.net)} of ${money(flow.income)} is left so far this month.',
            )
          : Insight(
              Mood.watch,
              'More went out than came in',
              'You’ve spent ${money(-flow.net)} beyond this month’s income.',
            ),
    );
  }

  final now = spendingByCategory(txs, month, parents: store.parents);
  final past = spendingByCategory(txs, before, parents: store.parents);
  final rises = [
    for (final e in now.entries)
      if (past[e.key] case final was? when e.value > was)
        (e.key, e.value - was, was),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  // Small changes aren't news.
  if (rises.firstOrNull case (final id, final more, final was)
      when more * 10 > was) {
    found.add(
      Insight(
        Mood.watch,
        '${store.category(id)?.name ?? 'Other'} grew the most',
        '${money(more)} more than by this day last month.',
        categoryId: id,
      ),
    );
  }

  // A subcategory's budget is part of its category's.
  final budgets = store.budgets.entries.where(
    (b) => !store.budgets.containsKey(store.parents[b.key]),
  );
  if (budgets.isNotEmpty) {
    final left = budgets.fold(
      0,
      (sum, b) => sum + b.value - store.spentOn(b.key),
    );
    final days = daysBetween(store.today, month.end) + 1;
    found.add(
      left > 0
          ? Insight(
              Mood.good,
              'You can spend ${money(left ~/ days)} a day',
              'That keeps you inside your budgets for the '
                  '${days == 1 ? 'last day' : '$days days'} left.',
            )
          : Insight(
              Mood.watch,
              'Your budgets are used up',
              left == 0
                  ? 'Nothing is left in them this month.'
                  : 'Together they’re over by ${money(-left)} this month.',
            ),
    );
  }

  Tx? largest;
  for (final t in txs) {
    if (t.kind == TxKind.expense &&
        month.contains(t.date) &&
        t.amount > (largest?.amount ?? 0)) {
      largest = t;
    }
  }
  if (largest != null) {
    final name = largest.payee.isEmpty
        ? store.categoryName(largest.categoryId)
        : largest.payee;
    found.add(
      Insight(
        Mood.plain,
        'Biggest expense: ${name.isEmpty ? 'Other' : name}',
        '${money(largest.amount)} on ${shortDay(largest.date)}, '
            '${(largest.amount * 100 / flow.expense).round()}% of what you spent.',
        categoryId: largest.categoryId,
      ),
    );
  }

  final repeating = store.recurring
      .where((r) => !r.paused && r.template.kind == TxKind.expense)
      .fold(
        0.0,
        (sum, r) =>
            sum +
            r.template.amount *
                switch (r.repeat) {
                  Repeat.weekly => 52 / 12,
                  Repeat.monthly => 1,
                  Repeat.yearly => 1 / 12,
                },
      );
  if (repeating > 0) {
    found.add(
      Insight(
        Mood.plain,
        'Repeating payments',
        'They take about ${money(repeating.round())} a month.',
      ),
    );
  }
  return found;
}
