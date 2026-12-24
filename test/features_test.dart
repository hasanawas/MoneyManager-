import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_wise/core/money.dart';
import 'package:wallet_wise/data/calc.dart';
import 'package:wallet_wise/data/export.dart';
import 'package:wallet_wise/data/export_files.dart';
import 'package:wallet_wise/data/import_file.dart';
import 'package:wallet_wise/data/insights.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/reminders.dart';
import 'package:wallet_wise/data/report.dart';
import 'package:wallet_wise/data/store.dart';

import 'helpers.dart';

Tx pay(String loan, int amount, DateTime date) => Tx(
  id: newId(),
  kind: TxKind.loan,
  amount: amount,
  accountId: 'bank',
  date: date,
  createdAt: 1,
  loanId: loan,
);

const lent = Loan(id: 'l', name: 'Nimal', lent: true, createdAt: 1);

void main() {
  group('Loans', () {
    test('move money without being spending, and count as yours', () {
      final s = newStore()..saveAccount(bank);
      s.saveLoan(lent, first: pay('l', -30000, d(2026, 12, 1)));
      expect(s.balance(bank), 70000);
      expect(s.loanBalance(s.loans.single), 30000);
      expect((s.netPosition, s.owedToYou), (100000, 30000));
      s.saveTransaction(pay('l', 10000, d(2026, 12, 10)));
      expect(s.loanBalance(s.loans.single), 20000);
      final flow = flowIn(s.transactions, s.month());
      expect((flow.income, flow.expense), (0, 0));
      expect(positionHistory(s, d(2026, 11, 25)).map((x) => x.$2).toSet(), {
        100000,
      });
      s.saveLoan(s.loans.single.copyWith(settled: true));
      expect((s.owedToYou, s.netPosition), (0, 80000));
      s.deleteLoan('l');
      expect(s.balance(bank), 100000);
      expect(s.transactions, isEmpty);
    });

    test('borrowing is a debt', () {
      final s = newStore()..saveAccount(bank);
      s.saveLoan(
        const Loan(id: 'b', name: 'Sis', lent: false, createdAt: 1),
        first: pay('b', 5000, d(2026, 12, 1)),
      );
      expect((s.totalHave, s.totalOwe, s.netPosition), (105000, 5000, 100000));
    });

    test('survive backups and a new currency', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveGoal(
          Goal(
            id: 'g',
            name: 'Bike',
            target: 90000,
            createdAt: 1,
            due: d(2027, 3, 1),
          ),
        )
        ..addToGoal('g', 30000)
        ..saveLoan(
          lent.copyWith(opening: 1000),
          first: pay('l', -10001, d(2026, 12, 1)),
        );
      final copy = newStore()..import(s.export());
      expect(copy.export(), s.export());
      copy.changeCurrency(Currency.byCode('USD'), rate: 1 / 300);
      expect(copy.loanBalance(copy.loans.single), (11001 / 300).round());
      expect((copy.goals.single.target, copy.savedFor('g')), (300, 100));

      final old = s.export()
        ..remove('loans')
        ..remove('goals')
        ..remove('goal_entries')
        ..['transactions'] = <Object?>[];
      copy.import(old);
      expect(copy.loans, isEmpty);
    });
  });

  test('a goal says what to put aside each month', () {
    final s = newStore();
    Goal goal(DateTime? due) =>
        Goal(id: 'g', name: 'Bike', target: 100000, createdAt: 1, due: due);
    s
      ..saveGoal(goal(d(2027, 3, 1)))
      ..addToGoal('g', 10000);
    expect(s.monthlyFor(s.goals.single), 30000);
    expect(s.monthlyFor(goal(null)), isNull);
    expect(s.monthlyFor(goal(d(2026, 12, 1))), isNull);
    s.addToGoal('g', 90000);
    expect(s.monthlyFor(s.goals.single), isNull);
    s.deleteGoal('g');
    expect(s.goalEntries, isEmpty);
  });

  group('Reminders', () {
    final now = DateTime(2026, 12, 23, 12);
    MoneyStore on([ReminderChoice c = const ReminderChoice(on: true)]) =>
        newStore()
          ..saveAccount(bank)
          ..saveAccount(card)
          ..setSetting('reminders', c.toJson());

    test('come before a card payment, until it is paid', () {
      final s = on()
        ..saveTransaction(tx(TxKind.expense, 5000, 'card', d(2026, 12, 10)));
      final all = remindersFor(s, now);
      expect(all.first.at, DateTime(2027, 1, 3, 9));
      expect(
        all.first.body,
        'Card payment due in 2 days, on 5 Jan: Rs\u00A050.00',
      );
      expect(all[1].body, 'Card payment due today: Rs\u00A050.00');
      s.saveTransaction(
        tx(TxKind.transfer, 5000, 'bank', d(2026, 12, 20), to: 'card'),
      );
      expect(remindersFor(s, now), isEmpty);
      // Spending after the statement is due a month later.
      s.saveTransaction(tx(TxKind.expense, 100, 'card', d(2026, 12, 21)));
      expect(remindersFor(s, now).first.at, DateTime(2027, 2, 3, 9));
    });

    test('come for bills and loans, as the person chose', () {
      final s =
          on(
              const ReminderChoice(
                on: true,
                daysBefore: {1},
                minute: 18 * 60 + 30,
              ),
            )
            ..saveTransaction(
              tx(TxKind.expense, 900, 'bank', d(2026, 12, 1), payee: 'Rent'),
              repeat: Repeat.monthly,
            )
            ..saveLoan(
              Loan(
                id: 'l',
                name: 'Nimal',
                lent: true,
                opening: 700,
                createdAt: 1,
                due: d(2026, 12, 25),
              ),
            );
      expect(remindersFor(s, now).map((r) => '$r'), [
        '2026-12-24 18:30:00.000 Nimal: Due to pay you back tomorrow: Rs\u00A07.00',
        '2026-12-31 18:30:00.000 Rent: Due tomorrow: Rs\u00A09.00',
        '2027-01-31 18:30:00.000 Rent: Due tomorrow: Rs\u00A09.00',
      ]);
      s.setSetting('hide', '1');
      expect(remindersFor(s, now).first.body, 'Due to pay you back tomorrow');
      s.setSetting(
        'reminders',
        const ReminderChoice(on: true, off: {ReminderKind.bills}).toJson(),
      );
      expect(remindersFor(s, now).map((r) => r.title).toSet(), {'Nimal'});
      s.setSetting('reminders', const ReminderChoice().toJson());
      expect(remindersFor(s, now), isEmpty);
    });

    test('say once when a budget runs low, and once when it is gone', () {
      final s = on()..setBudget('fun', 1000);
      void spend(int amount) => s.saveTransaction(
        tx(TxKind.expense, amount, 'bank', s.today, category: 'fun'),
      );
      expect(newBudgetAlerts(s, now), isEmpty);
      spend(850);
      expect(newBudgetAlerts(s, now).single.body, contains('85%'));
      spend(10);
      expect(newBudgetAlerts(s, now), isEmpty);
      spend(200);
      expect(newBudgetAlerts(s, now).single.body, contains('all of it'));
      expect(newBudgetAlerts(s, now), isEmpty);
    });
  });

  group('Import', () {
    List<List<String>> csv(String s) => readTable(utf8.encode(s));

    test('reads dates and amounts however a bank writes them', () {
      const day = DateOrder.dayFirst;
      for (final s in [
        '24/12/2026', '24-12-26', '2026-12-24', '24 Dec 2026', //
        'Dec 24, 2026', '20261224', '24.12.2026 10:45', '2026-12-24T10:00:00',
        'Thu, 24 December 2026',
      ]) {
        expect(parseAnyDate(s, day), d(2026, 12, 24), reason: s);
      }
      expect(parseAnyDate('12/24/2026', day), isNull);
      expect(parseAnyDate('31/02/2026', day), isNull);
      expect(parseAnyDate('Rent 12', day), isNull);
      for (final (s, v) in [
        ('1,234.50', 1234.5), ('1.234,50', 1234.5), ('Rs 1,234', 1234.0), //
        ('(12.50)', -12.5), ('-Rs. 12.50', -12.5), ('Rs -12.50', -12.5),
        ('12.50-', -12.5), ('100 DR', -100.0), ('100.00 CR', 100.0),
        ('12,5', 12.5), ('1,234,567', 1234567.0), ('−5', -5.0), ('+7', 7.0),
        ('1 234,50', 1234.5), ("1'234.50", 1234.5), ('LKR 90', 90.0),
      ]) {
        expect(parseLoose(s), v, reason: s);
      }
      expect(parseLoose('Order 12 of 30'), isNull);
      expect(parseLoose('24/12/2026'), isNull);
      expect(parseLoose(''), isNull);
    });

    test('works out a bank statement', () {
      final rows = csv(
        'Statement of account;;;;\r\n'
        'Date;Description;Debit;Credit;Balance\r\n'
        '01/12/2026;"Rent; December";65000,00;;100,00\r\n'
        '13/12/2026;Salary;;240000,00;1,00\r\n'
        'Closing balance;;;;5\r\n',
      );
      final plan = guessPlan(rows);
      expect((plan.header, plan.dates), (1, DateOrder.dayFirst));
      final s = newStore()..saveAccount(bank);
      final all = buildImport(s, rows, plan, bank);
      expect(all.map((r) => (r.tx?.kind, r.tx?.amount, r.tx?.payee)), [
        (TxKind.expense, 6500000, 'Rent; December'),
        (TxKind.income, 24000000, 'Salary'),
        (null, null, null),
      ]);
      expect(all.last.problem, 'No date');
    });

    test('tells month first from day first, and does without names', () {
      final rows = csv('12/01/2026,Coffee,4.50\n12/14/2026,Books,20\n');
      final plan = guessPlan(rows);
      expect((plan.header, plan.dates), (-1, DateOrder.monthFirst));
      expect(plan.columns, {
        ImportColumn.date: 0,
        ImportColumn.payee: 1,
        ImportColumn.amount: 2,
      });
      expect(plan.plusIsOut, isTrue);
    });

    test('flags what is already there, but not twice', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveTransaction(tx(TxKind.expense, 450, 'bank', d(2026, 12, 1)));
      final rows = csv(
        'Date,Amount,Category\n2026-12-01,-4.50,Tea\n'
        '2026-12-01,-4.50,Tea\n2026-12-02,-9,groceries\n2027-01-01,-1,\n',
      );
      final all = buildImport(s, rows, guessPlan(rows), bank);
      expect(all.map((r) => r.duplicate), [true, false, false, false]);
      expect(all.last.problem, 'Still to come');
      expect(all[2].tx!.categoryId, 'groceries');

      final before = jsonEncode(s.export());
      final (txs, categories) = finishImport(all.take(3).toList());
      expect(categories.single.name, 'Tea');
      s.addAll(txs, categories);
      expect(s.transactions, hasLength(4));
      s.removeAll(txs, categories);
      expect(jsonEncode(s.export()), before);
    });

    test('reads back the files this app makes', () async {
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(card)
        ..saveTransaction(
          tx(
            TxKind.expense,
            123456,
            'bank',
            d(2026, 12, 1),
            category: 'home',
            payee: 'Rent',
          ),
        )
        ..saveTransaction(
          tx(TxKind.transfer, 700, 'bank', d(2026, 12, 3), to: 'card'),
        )
        ..saveTransaction(tx(TxKind.income, 5, 'bank', d(2026, 12, 4)));
      final empty = newStore()..saveAccount(bank);
      void check(List<List<String>> rows) {
        final txs =
            buildImport(
                empty,
                rows,
                guessPlan(rows),
                bank,
              ).map((r) => r.tx).nonNulls.toList()
              ..sort((a, b) => a.date.compareTo(b.date));
        expect(txs.map((t) => (t.kind, t.amount, t.date)), [
          (TxKind.expense, 123456, d(2026, 12, 1)),
          (TxKind.income, 5, d(2026, 12, 4)),
        ]);
        expect((txs.first.payee, txs.first.categoryId), ('Rent', 'home'));
      }

      check(readTable(Uint8List.fromList(csvBytes(s.toCsv()))));
      final bytes = await makeExport(
        buildExport(
          s,
          const ExportSpec(
            id: 'x',
            name: 'All',
            range: ReportRange.allTime,
            format: ExportFormat.excel,
            kinds: {TxKind.expense, TxKind.income},
          ),
        ),
      );
      check(readTable(Uint8List.fromList(bytes)));
    });

    test('says no to files it cannot read', () {
      expect(
        () => readTable(Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 1])),
        throwsFormatException,
      );
      expect(
        () => readTable(Uint8List.fromList([0x50, 0x4B, 3, 4, 5])),
        throwsA(anything),
      );
      expect(readTable(Uint8List(0)), isEmpty);
    });
  });
}
