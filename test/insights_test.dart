import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_wise/core/dates.dart';
import 'package:wallet_wise/data/calc.dart';
import 'package:wallet_wise/data/insights.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/store.dart';

import 'helpers.dart';

void main() {
  MoneyStore spent() => newStore()
    ..saveAccount(bank)
    ..saveAccount(card)
    ..saveTransaction(
      tx(TxKind.income, 5000, 'bank', d(2026, 12, 1), category: 'salary'),
    )
    ..saveTransaction(
      tx(TxKind.expense, 900, 'card', d(2026, 11, 10), category: 'fun'),
    )
    ..saveTransaction(
      tx(TxKind.expense, 4000, 'bank', d(2026, 11, 28), category: 'home'),
    )
    ..saveTransaction(
      tx(TxKind.expense, 1000, 'bank', d(2026, 12, 20), category: 'fun'),
    )
    ..saveTransaction(
      tx(TxKind.expense, 500, 'bank', d(2026, 12, 20), category: 'home'),
    )
    ..saveTransaction(
      tx(TxKind.transfer, 900, 'bank', d(2026, 12, 21), to: 'card'),
    );

  test('the balance history agrees with the balance on each day', () {
    final s = spent();
    final from = d(2026, 11, 1);
    final days = positionHistory(s, from);
    expect(days.length, daysBetween(from, s.today) + 1);
    expect(days.first.$1, from);
    expect(days.last, (s.today, s.netPosition));
    for (final (day, amount) in days) {
      expect(
        amount,
        balanceOf(bank, s.transactions, upTo: day) +
            balanceOf(card, s.transactions, upTo: day),
        reason: isoDay(day),
      );
    }
  });

  test('spending adds up day by day', () {
    final s = spent();
    final days = runningSpending(s.transactions, s.month(), until: s.today);
    expect(days, hasLength(23));
    expect(days[18], 0);
    expect(days[19], 1500);
    expect(days.last, 1500);
  });

  test('last month is compared up to the same day', () {
    expect('${sameDaysBefore(spent())}', '1 Nov to 23 Nov 2026');
    // 31 March has no match in February.
    final march = newStore(today: d(2026, 3, 31));
    expect('${sameDaysBefore(march)}', '1 Feb to 28 Feb 2026');
  });

  test('says what changed', () {
    final s = spent()..setBudget('fun', 1900);
    final all = insightsOf(s, (minor) => '#$minor');
    String body(String title) => all.singleWhere((x) => x.title == title).body;
    // The rent on 28 November came later than today's day of the month.
    expect(body('Spending is up'), '#600 more than by this day last month.');
    expect(
      body('You’ve kept 70% of your income'),
      '#3500 of #5000 is left so far this month.',
    );
    expect(
      body('Entertainment grew the most'),
      '#100 more than by this day last month.',
    );
    expect(body('You can spend #100 a day'), contains('9 days left'));
    expect(body('Biggest expense: Entertainment'), contains('67%'));
  });

  test('says nothing before there is anything to say', () {
    expect(insightsOf(newStore(), (m) => '$m'), isEmpty);
    expect(positionHistory(newStore(), d(2026, 12, 23)).single.$2, 0);
  });
}
