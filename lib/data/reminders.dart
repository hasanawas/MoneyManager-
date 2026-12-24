import 'dart:convert';

import '../core/dates.dart';
import 'calc.dart';
import 'models.dart';
import 'store.dart';

enum ReminderKind {
  cards('Credit card payments', 'Before each due date'),
  bills('Repeating payments', 'Rent, subscriptions and other bills'),
  loans('Lent and borrowed', 'Before the day to pay back'),
  budgets('Budgets', 'When 80% is used, and when it runs out');

  const ReminderKind(this.label, this.about);
  final String label, about;
}

class Reminder {
  const Reminder(this.at, this.title, this.body);

  final DateTime at;
  final String title, body;

  @override
  String toString() => '$at $title: $body';
}

/// What the person chose about reminders.
class ReminderChoice {
  const ReminderChoice({
    this.on = false,
    this.off = const {},
    this.daysBefore = const {2, 0},
    this.minute = 9 * 60,
  });

  final bool on;

  /// Kinds that are switched off.
  final Set<ReminderKind> off;
  final Set<int> daysBefore;

  /// Minutes after midnight.
  final int minute;

  bool wants(ReminderKind k) => on && !off.contains(k);

  ReminderChoice copyWith({
    bool? on,
    Set<ReminderKind>? off,
    Set<int>? daysBefore,
    int? minute,
  }) => ReminderChoice(
    on: on ?? this.on,
    off: off ?? this.off,
    daysBefore: daysBefore ?? this.daysBefore,
    minute: minute ?? this.minute,
  );

  String toJson() => jsonEncode({
    'on': on,
    'off': [for (final k in off) k.name],
    'days': daysBefore.toList(),
    'minute': minute,
  });

  factory ReminderChoice.fromJson(String s) {
    final m = jsonDecode(s) as Map<String, Object?>;
    return ReminderChoice(
      on: m['on'] as bool,
      off: {
        for (final k in m['off'] as List) ?ReminderKind.values.asNameMap()[k],
      },
      daysBefore: {for (final d in m['days'] as List) d as int},
      minute: m['minute'] as int,
    );
  }
}

/// Null until the person has been asked.
ReminderChoice? reminderChoice(MoneyStore store) =>
    switch (store.setting('reminders')) {
      final s? => ReminderChoice.fromJson(s),
      null => null,
    };

/// Phones hold a limited number of these, and the app sets them anew each time
/// it opens or something changes.
const _most = 60, _daysAhead = 62;

/// Everything to remind of after [now], soonest first.
List<Reminder> remindersFor(MoneyStore store, DateTime now) {
  final choice = reminderChoice(store) ?? const ReminderChoice();
  // Someone who hides or locks amounts won't want them on the lock screen.
  final secret = store.hideAmounts || store.lockEnabled;
  final found = <Reminder>[];

  void add(DateTime due, String title, String what, int? amount) {
    if (daysBetween(store.today, due) > _daysAhead) return;
    for (final n in choice.daysBefore) {
      final day = addDays(due, -n);
      final at = DateTime(
        day.year,
        day.month,
        day.day,
        choice.minute ~/ 60,
        choice.minute % 60,
      );
      if (!at.isAfter(now)) continue;
      final when = switch (n) {
        0 => 'today',
        1 => 'tomorrow',
        _ => 'in $n days, on ${shortDay(due)}',
      };
      final sum = secret || amount == null
          ? ''
          : ': ${store.currency.format(amount)}';
      found.add(Reminder(at, title, '$what $when$sum'));
    }
  }

  if (choice.wants(ReminderKind.cards)) {
    for (final card in store.creditCards) {
      if (card.statementDay == null || card.dueDay == null) continue;
      var day = store.today;
      // This statement, then the next two if something will be on them.
      for (var i = 0; i < 3; i++) {
        final s = cardStatus(card, store.transactions, day);
        if (s.due > 0) {
          add(
            s.dueDate!,
            card.name,
            'Card payment due',
            // Later ones can still grow.
            i == 0 ? s.due : null,
          );
        }
        final closed = s.statementDate!;
        day = addDays(
          clampedDay(closed.year, closed.month + 1, card.statementDay!),
          1,
        );
      }
    }
  }
  if (choice.wants(ReminderKind.bills)) {
    for (final r in store.recurring) {
      final t = r.template;
      if (r.paused || t.kind == TxKind.income) continue;
      final name = t.payee.isNotEmpty
          ? t.payee
          : t.kind == TxKind.transfer
          ? 'Transfer to ${store.account(t.toAccountId)?.name}'
          : store.category(t.categoryId)?.name ?? 'Payment';
      for (var n = r.done; ; n++) {
        final due = r.occurrence(n);
        if (daysBetween(store.today, due) > _daysAhead) break;
        add(due, name, 'Due', t.amount);
      }
    }
  }
  if (choice.wants(ReminderKind.loans)) {
    for (final l in store.loans) {
      final balance = store.loanBalance(l);
      if (l.due == null || balance == 0) continue;
      add(
        l.due!,
        l.name,
        balance > 0 ? 'Due to pay you back' : 'You’re due to pay back',
        balance.abs(),
      );
    }
  }
  found.sort((a, b) => a.at.compareTo(b.at));
  return found.take(_most).toList();
}

/// 1 once a budget is 80% used, 2 once it's all gone.
Map<String, int> budgetLevels(MoneyStore store) => {
  for (final MapEntry(key: id, value: budget) in store.budgets.entries)
    id: switch (store.spentOn(id)) {
      final spent when spent >= budget => 2,
      final spent when spent * 10 >= budget * 8 => 1,
      _ => 0,
    },
};

/// The budgets that reached a new level since the last call this month.
List<Reminder> newBudgetAlerts(MoneyStore store, DateTime now) {
  final month = isoDay(store.month().start);
  final saved = switch (store.setting('budget_alerts')) {
    final s? => jsonDecode(s) as Map<String, Object?>,
    null => const <String, Object?>{},
  };
  final before = saved['month'] == month
      ? (saved['levels'] as Map).cast<String, int>()
      : const <String, int>{};
  final levels = budgetLevels(store);
  final wanted = (reminderChoice(store) ?? const ReminderChoice()).wants(
    ReminderKind.budgets,
  );
  final alerts = [
    if (wanted)
      for (final MapEntry(key: id, value: level) in levels.entries)
        if (level > (before[id] ?? 0))
          Reminder(
            now,
            '${store.categoryName(id)} budget',
            level == 2
                ? 'You’ve used all of it for this month.'
                : 'You’ve used ${store.spentOn(id) * 100 ~/ store.budgets[id]!}% '
                      'of it for this month.',
          ),
  ];
  final text = jsonEncode({'month': month, 'levels': levels});
  if (text != store.setting('budget_alerts')) {
    store.setSetting('budget_alerts', text);
  }
  return alerts;
}
