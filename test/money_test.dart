import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_wise/core/dates.dart';
import 'package:wallet_wise/core/money.dart';
import 'package:wallet_wise/data/backup.dart';
import 'package:wallet_wise/data/calc.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/native_database.dart';
import 'package:wallet_wise/data/report.dart';
import 'package:wallet_wise/data/report_pdf.dart';

import 'package:sqlite3/sqlite3.dart' show sqlite3;
import 'package:wallet_wise/data/store.dart';

import 'helpers.dart';

void main() {
  final lkr = Currency.byCode('LKR');

  group('amounts', () {
    test('reads what people type', () {
      expect(lkr.parse('1,250.5'), 125050);
      expect(lkr.parse('.05'), 5);
      expect(lkr.parse('19.99'), 1999);
      expect(lkr.parse('0'), 0);
      for (final bad in ['', '.', 'abc', '1.234', '-5', '1.2.3']) {
        expect(lkr.parse(bad), isNull, reason: bad);
      }
      expect(Currency.byCode('JPY').parse('500'), 500);
      expect(Currency.byCode('JPY').parse('5.5'), isNull);
      expect(Currency.byCode('KWD').parse('1.5'), 1500);
    });

    test('shows them', () {
      expect(lkr.format(123456789), 'Rs\u00A01,234,567.89');
      expect(lkr.format(-5), '−Rs\u00A00.05');
      expect(Currency.byCode('USD').format(100, plus: true), r'+$1.00');
      expect(lkr.parse(lkr.editable(125005)), 125005);
      expect(Currency.byCode('KWD').format(1500), 'KD\u00A01.500');
    });
  });

  group('balances', () {
    test('a transfer moves money without changing the total', () {
      final s = newStore()..saveAccount(bank);
      s.saveAccount(
        const Account(id: 'cash', name: 'Cash', type: AccountType.cash),
      );
      s.saveTransaction(
        tx(TxKind.transfer, 30000, 'bank', s.today, to: 'cash'),
        fee: 500,
      );
      expect(s.balance(s.account('bank')!), 69500);
      expect(s.balance(s.account('cash')!), 30000);
      expect(s.netPosition, 99500);
      final flow = flowIn(s.transactions, s.month());
      expect((flow.income, flow.expense), (0, 500));
    });

    test('a debit card spends from its bank account, counted once', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(debit);
      s.saveTransaction(
        tx(TxKind.expense, 2500, 'bank', s.today, card: 'debit'),
      );
      expect(s.balance(s.account('debit')!), 97500);
      expect(s.netPosition, 97500);
    });

    test('paying a credit card is not spending', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(card);
      s.saveTransaction(tx(TxKind.expense, 40000, 'card', s.today));
      s.saveTransaction(
        tx(TxKind.transfer, 40000, 'bank', s.today, to: 'card'),
      );
      expect(s.totalOwe, 0);
      expect(s.netPosition, 60000);
      expect(flowIn(s.transactions, s.month()).expense, 40000);
    });

    group('changing the currency', () {
      final usd = Currency.byCode('USD'), jpy = Currency.byCode('JPY');
      MoneyStore filled() => newStore()
        ..saveAccount(bank)
        ..saveAccount(card)
        ..setBudget('groceries', 300000)
        ..saveTransaction(
          tx(
            TxKind.expense,
            100,
            'bank',
            d(2026, 12, 1),
            category: 'groceries',
          ),
          repeat: Repeat.monthly,
        )
        ..saveTransaction(tx(TxKind.expense, 33333, 'card', d(2026, 12, 2)))
        ..saveTransaction(
          tx(TxKind.transfer, 10001, 'bank', d(2026, 12, 3), to: 'card'),
        );

      test('converts balances exactly and every amount', () {
        final s = filled();
        final before = {for (final a in s.accounts) a.id: s.balance(a)};
        s.changeCurrency(usd, rate: 1 / 300);
        expect(s.currency.code, 'USD');
        for (final a in s.accounts) {
          expect(s.balance(a), (before[a.id]! / 300).round());
        }
        expect(s.account('card')!.creditLimit, 1667);
        expect(s.budgets['groceries'], 1000);
        expect(s.recurring.single.template.amount, 1, reason: 'never zero');
        expect(s.transactions.map((t) => t.amount), [33, 111, 1]);
        expect(s.transactions.first.originalAmount, isNull);
      });

      test('can keep showing old transactions as they were', () {
        final s = filled()
          ..changeCurrency(usd, rate: 1 / 300, keepOriginals: true)
          ..changeCurrency(jpy, rate: 150, keepOriginals: true);
        final t = s.transactions.first;
        expect((t.originalAmount, t.originalCurrency), (10001, 'LKR'));
        expect(t.amount, 50);
        final copy = newStore()..import(s.export());
        expect(copy.transactions.first.originalCurrency, 'LKR');
        expect(s.toCsv(), contains(',100.01,LKR'));
      });

      test('can change only the symbol, whatever the decimals', () {
        final s = filled()..changeCurrency(jpy, rate: 1);
        expect(s.account('card')!.creditLimit, 5000);
        expect(s.transactions[1].amount, 333);
      });
    });

    test('keeps a picture and category colors in backups', () {
      final s = newStore()
        ..photo = Uint8List.fromList([1, 2, 3])
        ..setSetting('name', 'Dana')
        ..saveCategory(
          const Category(
            id: 'pets',
            name: 'Pets',
            income: false,
            icon: 'pet',
            color: 'pink',
          ),
        );
      final copy = newStore()..import(s.export());
      expect(copy.photo, [1, 2, 3]);
      expect(copy.ownerName, 'Dana');
      expect(copy.category('pets')!.color, 'pink');
      copy.photo = null;
      expect(copy.photo, isNull);
    });

    test('opens a file made by version 1.0', () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/money.db';
      final key = 'ab' * 32;
      final old = sqlite3.open(path)..execute("PRAGMA key = '$key'");
      old
        ..execute(File('test/version_1.sql').readAsStringSync())
        ..close();
      final db = openMoneyFile(path, key: key);
      final s = newStore(db: db);
      expect(s.transactions.single.payee, 'Keells');
      expect(s.balance(s.accounts.single), 75000);
      expect(s.category('groceries')!.color, isNull);
      s.changeCurrency(
        Currency.byCode('USD'),
        rate: 1 / 300,
        keepOriginals: true,
      );
      expect(s.transactions.single.originalAmount, 25000);
      db.close();
    });

    test('a subcategory counts towards its category', () {
      final db = openMoneyInMemory();
      final s = newStore(db: db)
        ..saveAccount(bank)
        ..saveCategory(
          const Category(
            id: 'lunch',
            name: 'Lunch',
            income: false,
            icon: 'food',
            parentId: 'eating-out',
          ),
        )
        ..setBudget('eating-out', 1000)
        ..saveTransaction(
          tx(TxKind.expense, 300, 'bank', d(2026, 12, 1), category: 'lunch'),
        )
        ..saveTransaction(
          tx(
            TxKind.expense,
            200,
            'bank',
            d(2026, 12, 2),
            category: 'eating-out',
          ),
        );
      expect(s.categoryName('lunch'), 'Eating out: Lunch');
      expect(s.spentOn('eating-out'), 500);
      expect(s.spentOn('lunch'), 300);
      expect(
        spendingByCategory(s.transactions, s.month(), parents: s.parents),
        {'eating-out': 500},
      );
      Report run({Set<String> only = const {}, bool split = false}) =>
          runReport(
            ReportSpec(id: '', name: '', categories: only),
            s.transactions,
            today: s.today,
            parents: s.parents,
            splitCategories: split,
          );
      expect(run(only: {'eating-out'}).total, 500);
      expect(run(only: {'lunch'}).total, 300);
      expect(run().rows.single.key, 'eating-out');
      expect(run(split: true).rows.map((r) => r.key), ['lunch', 'eating-out']);

      // A backup keeps it, whichever comes first in the file.
      final copy = newStore()..import(s.export());
      expect(copy.parents, {'lunch': 'eating-out'});

      s.deleteCategory(s.category('lunch')!);
      expect(s.transactions.map((t) => t.categoryId).toSet(), {'eating-out'});
      expect(newStore(db: db).spentOn('eating-out'), 500);
    });

    test('deleting a category deletes its subcategories', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveCategory(
          const Category(
            id: 'lunch',
            name: 'Lunch',
            income: false,
            icon: 'food',
            parentId: 'eating-out',
          ),
        )
        ..saveTransaction(
          tx(TxKind.expense, 300, 'bank', d(2026, 12, 1), category: 'lunch'),
        )
        ..deleteCategory(
          Category(
            id: 'eating-out',
            name: 'Eating out',
            income: false,
            icon: 'food',
          ),
        );
      expect(s.category('lunch'), isNull);
      expect(s.transactions.single.categoryId, Category.otherExpense);
    });

    test('a new person starts without ready-made categories', () {
      final s = newStore(bare: true);
      expect(s.categories.map((c) => c.name), ['Other', 'Other']);
      expect(s.unusedCategories, isEmpty);
    });

    test('the ready-made ones go, except those in use or changed', () {
      final old = newStore()
        ..saveAccount(bank)
        ..saveTransaction(
          tx(TxKind.expense, 5, 'bank', d(2026, 12, 1), category: 'home'),
        )
        ..setBudget('fun', 100)
        ..saveReport(
          const ReportSpec(id: 'r', name: 'R', categories: {'travel'}),
        )
        ..saveCategory(
          const Category(
            id: 'bills',
            name: 'My bills',
            income: false,
            icon: 'bill',
          ),
        );
      final backup = old.export();
      (backup['settings']! as List).removeWhere(
        (r) => (r as Map)['id'] == 'own_categories',
      );
      final db = openMoneyInMemory();
      final s = newStore(db: db, bare: true)..import(backup);
      expect(
        s.categories.where((c) => !c.isFallback).map((c) => c.id).toSet(),
        {'home', 'fun', 'travel', 'bills'},
      );
      // One made later under the same name isn't touched.
      s.saveCategory(
        const Category(
          id: 'health',
          name: 'Health',
          income: false,
          icon: 'health',
        ),
      );
      expect(newStore(db: db).category('health'), isNotNull);
    });

    test('knows the balance each transaction left', () {
      final first = tx(TxKind.expense, 300, 'bank', d(2026, 12, 1));
      final pay = tx(TxKind.transfer, 200, 'bank', d(2026, 12, 3), to: 'card');
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(card)
        ..saveTransaction(first)
        ..saveTransaction(pay)
        ..saveTransaction(tx(TxKind.expense, 500, 'card', d(2026, 12, 2)));
      expect(s.balanceAfter(first, 'bank'), 99700);
      expect(s.balanceAfter(pay, 'bank'), 99500);
      expect(s.balanceAfter(pay, 'card'), -300);
      expect(s.balanceAfter(first, 'card'), isNull);
      s.deleteTransaction(first.id);
      expect(s.balanceAfter(pay, 'bank'), 99800);
    });

    test('categories keep the order they are put in', () {
      final s = newStore();
      List<String> ids({bool income = false}) => [
        for (final c in s.categories)
          if (c.income == income) c.id,
      ];
      final incomeBefore = ids(income: true);
      s.moveCategory(s.category('travel')!, 0);
      s.moveCategory(s.category('groceries')!, 1);
      expect(ids().take(2), ['travel', 'groceries']);
      expect(ids().last, Category.otherExpense);
      expect(ids(income: true), incomeBefore);
      s.saveCategory(
        const Category(id: 'pets', name: 'Pets', income: false, icon: 'other'),
      );
      expect(ids()[ids().length - 2], 'pets');

      final copy = newStore()..import(s.export());
      expect(copy.categories.first.id, 'travel');
    });

    test('updating a balance is not income or spending', () {
      final s = newStore()..saveAccount(bank);
      s.updateBalance(bank, 87000);
      expect(s.balance(s.account('bank')!), 87000);
      final flow = flowIn(s.transactions, s.month());
      expect((flow.income, flow.expense), (0, 0));
    });
  });

  group('credit card statements', () {
    test('splits billed from unbilled, and payments reduce what is due', () {
      final txs = [
        tx(
          TxKind.expense,
          10000,
          'card',
          d(2026, 12, 15),
        ), // on the statement day
        tx(TxKind.expense, 7000, 'card', d(2026, 12, 16)),
        tx(TxKind.transfer, 4000, 'bank', d(2026, 12, 20), to: 'card'),
      ];
      final s = cardStatus(card, txs, d(2026, 12, 23));
      expect(s.statementDate, d(2026, 12, 15));
      expect(s.dueDate, d(2027, 1, 5));
      expect(s.due, 6000);
      expect(s.unbilled, 7000);
      expect(s.owed, 13000);
      expect(s.available, 487000);
      expect(s.overdue(d(2027, 1, 5)), isFalse);
      expect(s.overdue(d(2027, 1, 6)), isTrue);
    });

    test('statement is still open on its own day', () {
      final s = cardStatus(card, const [], d(2026, 12, 15));
      expect(s.statementDate, d(2026, 11, 15));
    });

    test('day 31 works in short months', () {
      const c = Account(
        id: 'c',
        name: 'c',
        type: AccountType.creditCard,
        statementDay: 31,
        dueDay: 20,
      );
      final s = cardStatus(c, const [], d(2027, 3, 1));
      expect(s.statementDate, d(2027, 2, 28));
      expect(s.dueDate, d(2027, 3, 20));
    });

    test('overpaying leaves nothing due', () {
      final s = cardStatus(card, [
        tx(TxKind.transfer, 500, 'bank', d(2026, 12, 1), to: 'card'),
      ], d(2026, 12, 23));
      expect((s.due, s.owed, s.available), (0, -500, 500500));
    });
  });

  group('repeating', () {
    test('catches up on missed months and keeps the 31st', () {
      final db = openMoneyInMemory();
      final s = newStore(db: db, today: d(2027, 1, 31))..saveAccount(bank);
      s.saveTransaction(
        tx(TxKind.expense, 1000, 'bank', d(2027, 1, 31)),
        repeat: Repeat.monthly,
      );
      final later = newStore(db: db, today: d(2027, 4, 15));
      expect(later.transactions.map((t) => isoDay(t.date)), [
        '2027-03-31',
        '2027-02-28',
        '2027-01-31',
      ]);
      expect(newStore(db: db, today: d(2027, 4, 15)).transactions.length, 3);
      expect(later.recurring.single.next, d(2027, 4, 30));
    });

    test('resuming skips the paused time', () {
      final db = openMoneyInMemory();
      final s = newStore(db: db, today: d(2027, 1, 1))..saveAccount(bank);
      s.saveTransaction(
        tx(TxKind.expense, 1000, 'bank', d(2027, 1, 1)),
        repeat: Repeat.weekly,
      );
      s.setRecurringPaused(s.recurring.single, true);
      final later = newStore(db: db, today: d(2027, 2, 2));
      expect(later.transactions.length, 1);
      later.setRecurringPaused(later.recurring.single, false);
      expect(later.transactions.length, 1);
      expect(later.recurring.single.next, d(2027, 2, 5));
    });
  });

  group('payday months', () {
    test('run from payday to the day before the next', () {
      final p = moneyMonth(d(2026, 12, 23), startDay: 25);
      expect((p.start, p.end), (d(2026, 11, 25), d(2026, 12, 24)));
      final next = moneyMonth(d(2026, 12, 25), startDay: 25);
      expect((next.start, next.end), (d(2026, 12, 25), d(2027, 1, 24)));
      final back = moneyMonth(d(2027, 1, 3), startDay: 25, back: 1);
      expect((back.start, back.end), (d(2026, 11, 25), d(2026, 12, 24)));
      final plain = moneyMonth(d(2027, 2, 10));
      expect((plain.start, plain.end), (d(2027, 2, 1), d(2027, 2, 28)));
    });
  });

  group('reports', () {
    final txs = [
      tx(
        TxKind.expense,
        300,
        'bank',
        d(2026, 12, 20),
        category: 'home',
        payee: 'Keells',
      ),
      tx(
        TxKind.expense,
        200,
        'card',
        d(2026, 11, 30),
        category: 'fun',
        payee: 'keells ',
      ),
      tx(
        TxKind.expense,
        900,
        'bank',
        d(2025, 12, 31),
        category: 'home',
        card: 'debit',
      ),
      tx(TxKind.income, 5000, 'bank', d(2026, 12, 1), category: 'salary'),
      tx(TxKind.transfer, 700, 'bank', d(2026, 12, 2), to: 'card'),
    ];
    Report run(ReportSpec s) => runReport(s, txs, today: d(2026, 12, 23));

    test('filter by dates, accounts and categories', () {
      expect(run(const ReportSpec(id: '', name: '')).total, 300);
      expect(
        run(const ReportSpec(id: '', name: '', range: ReportRange.thisYear))
            .total,
        500,
      );
      expect(
        run(const ReportSpec(id: '', name: '', range: ReportRange.allTime))
            .total,
        1400,
      );
      expect(
        run(
          const ReportSpec(
            id: '',
            name: '',
            range: ReportRange.allTime,
            accounts: {'debit'},
          ),
        ).total,
        900,
      );
      expect(
        run(
          const ReportSpec(
            id: '',
            name: '',
            range: ReportRange.allTime,
            categories: {'fun'},
          ),
        ).total,
        200,
      );
      final dates = ReportSpec(
        id: '',
        name: '',
        range: ReportRange.custom,
        from: d(2026, 11, 30),
        to: d(2026, 12, 20),
      );
      expect(run(dates).total, 500);
      expect(run(const ReportSpec(id: '', name: '', income: true)).total, 5000);
    });

    test('group the same shop spelled differently', () {
      final r = run(
        const ReportSpec(
          id: '',
          name: '',
          range: ReportRange.thisYear,
          group: ReportGroup.payee,
        ),
      );
      expect(r.rows.map((x) => (x.key, x.amount, x.count)), [
        ('Keells', 500, 2),
      ]);
    });

    test('are saved, and follow a deleted category', () {
      final db = openMoneyInMemory();
      final s = newStore(db: db);
      expect(s.reports, hasLength(3));
      s.saveReport(
        ReportSpec(
          id: 'mine',
          name: 'Mine',
          range: ReportRange.custom,
          from: d(2026, 1, 2),
          to: d(2026, 3, 4),
          categories: const {'fun'},
        ),
      );
      s.deleteReport('places');
      s.deleteCategory(s.category('fun')!);
      final again = newStore(db: db).reports;
      expect(again.map((r) => r.id), ['spending', 'income', 'mine']);
      expect(again.last.categories, {Category.otherExpense});
      expect(again.last.from, d(2026, 1, 2));
    });

    test('make a PDF, even with names the font cannot draw', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final s = newStore()..saveAccount(bank);
      s.saveTransaction(
        tx(TxKind.expense, 300, 'bank', s.today, payee: 'කඩේ ☕'),
      );
      final spec = s.reports.first;
      final r = runReport(spec, s.transactions, today: s.today);
      final bytes = await reportPdf(s, spec, r);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      final out = Platform.environment['SHOTS'];
      if (out != null) File('$out/report.pdf').writeAsBytesSync(bytes);
    });
  });

  group('safety', () {
    test('the data file is unreadable without its key', () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/m.db';
      final db = openMoneyFile(path, key: 'a' * 64);
      final s = newStore(db: db)
        ..saveAccount(
          const Account(
            id: 'x',
            name: 'FindMeInTheFile',
            type: AccountType.bank,
          ),
        );
      expect(s.accounts, hasLength(1));
      db.close();
      final raw = String.fromCharCodes(File(path).readAsBytesSync());
      expect(raw.contains('FindMeInTheFile'), isFalse);
      expect(raw.startsWith('SQLite format'), isFalse);
      expect(() => openMoneyFile(path, key: 'b' * 64), throwsA(anything));
      final again = openMoneyFile(path, key: 'a' * 64);
      expect(newStore(db: again).accounts.single.name, 'FindMeInTheFile');
      again.close();
    });

    test('a backup restores everything, only with its password', () async {
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(debit);
      s.saveTransaction(
        tx(TxKind.expense, 1, 'bank', s.today, card: 'debit', category: 'home'),
        repeat: Repeat.yearly,
      );
      s.setBudget('home', 900);
      final file = await sealBackup(s.export(), 'correct horse', rounds: 1000);
      expect(openBackup(file, 'wrong'), throwsA(isA<WrongPassword>()));
      final other = newStore()..import(await openBackup(file, 'correct horse'));
      expect(other.export(), s.export());
    });

    test('a bad backup changes nothing', () {
      final s = newStore()..saveAccount(bank);
      final bad = s.export()
        ..['transactions'] = [
          tx(TxKind.expense, 5, 'missing', s.today).toMap(),
        ];
      expect(() => s.import(bad), throwsA(anything));
      expect(s.accounts.single.id, 'bank');
      expect(newStore().accounts, isEmpty);
    });

    test('deleting a category keeps its transactions', () {
      final s = newStore()..saveAccount(bank);
      s.saveTransaction(
        tx(TxKind.expense, 5, 'bank', s.today, category: 'fun'),
      );
      s.setBudget('fun', 10);
      s.deleteCategory(s.category('fun')!);
      expect(s.transactions.single.categoryId, Category.otherExpense);
      expect(s.budgets, isEmpty);
    });

    test('accounts in use cannot be deleted', () {
      final s = newStore()
        ..saveAccount(bank)
        ..saveAccount(debit);
      expect(() => s.deleteAccount('bank'), throwsStateError);
      s.deleteAccount('debit');
      s.deleteAccount('bank');
      expect(s.accounts, isEmpty);
    });

    test('spreadsheet cells cannot run as formulas', () {
      final s = newStore()..saveAccount(bank);
      s.saveTransaction(
        tx(TxKind.expense, 150, 'bank', s.today, payee: '=1+1 "x"'),
      );
      expect(s.toCsv(), contains('"\'=1+1 ""x"""'));
      expect(s.toCsv(), contains('Expense,-1.50,'));
    });
  });
}
