import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wallet_wise/app.dart';
import 'package:wallet_wise/core/money.dart';
import 'package:wallet_wise/core/photo.dart';
import 'package:wallet_wise/data/calc.dart';
import 'package:wallet_wise/data/export.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/store.dart';
import 'package:wallet_wise/data/phone_lock.dart';
import 'package:wallet_wise/data/reminders.dart';
import 'package:wallet_wise/ui/screens/account_detail.dart';
import 'package:wallet_wise/ui/screens/account_form.dart';
import 'package:wallet_wise/ui/screens/activity.dart';
import 'package:wallet_wise/ui/screens/overview.dart';
import 'package:wallet_wise/ui/screens/categories.dart';
import 'package:wallet_wise/ui/screens/change_currency.dart';
import 'package:wallet_wise/ui/screens/customize_home.dart';
import 'package:wallet_wise/ui/screens/exports.dart';
import 'package:wallet_wise/ui/screens/goals.dart';
import 'package:wallet_wise/ui/screens/import_page.dart';
import 'package:wallet_wise/ui/screens/insights.dart';
import 'package:wallet_wise/ui/screens/loans.dart';
import 'package:wallet_wise/ui/screens/privacy.dart';
import 'package:wallet_wise/ui/screens/profile.dart';
import 'package:wallet_wise/ui/screens/reminders.dart';
import 'package:wallet_wise/ui/screens/report_form.dart';
import 'package:wallet_wise/ui/screens/reports.dart';
import 'package:wallet_wise/ui/screens/settings.dart';
import 'package:wallet_wise/ui/screens/statistics.dart';
import 'package:wallet_wise/ui/screens/themes.dart';
import 'package:wallet_wise/ui/screens/transaction_form.dart';
import 'package:wallet_wise/ui/theme.dart';
import 'package:wallet_wise/ui/widgets/common.dart';
import 'package:wallet_wise/ui/widgets/lock_gate.dart';

import 'helpers.dart';

/// Set SHOTS to a folder to save a picture of every screen there.
final shots = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  Future<ByteData> file(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());
  final figtree = FontLoader('Figtree');
  for (final w in [400, 500, 600, 700]) {
    figtree.addFont(file('assets/fonts/Figtree-$w.ttf'));
  }
  await figtree.load();
  final sdk = Platform.environment['FLUTTER_ROOT'];
  if (sdk != null) {
    await (FontLoader('MaterialIcons')..addFont(
          file(
            '$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ),
        ))
        .load();
  }
}

MoneyStore sampleStore() {
  final s = newStore()
    ..setSetting('onboarded', '1')
    ..saveAccount(
      const Account(
        id: 'bank',
        name: 'Commercial Bank',
        type: AccountType.bank,
        last4: '4821',
        openingBalance: 18450000,
      ),
    )
    ..saveAccount(
      const Account(
        id: 'savings',
        name: 'Rainy day',
        type: AccountType.savings,
        openingBalance: 42000000,
        style: 1,
      ),
    )
    ..saveAccount(
      const Account(
        id: 'cash',
        name: 'Wallet cash',
        type: AccountType.cash,
        openingBalance: 1250000,
        style: 2,
      ),
    )
    ..saveAccount(
      const Account(
        id: 'card',
        name: 'Visa Platinum',
        type: AccountType.creditCard,
        last4: '9034',
        creditLimit: 50000000,
        statementDay: 15,
        dueDay: 25,
      ),
    )
    ..saveAccount(
      const Account(
        id: 'debit',
        name: 'Everyday debit',
        type: AccountType.debitCard,
        last4: '1177',
        linkedAccountId: 'bank',
        style: 3,
      ),
    );
  for (var m = 0; m < 6; m++) {
    s.saveTransaction(
      tx(
        TxKind.income,
        24000000 - m * 400000,
        'bank',
        DateTime(2026, 12 - m),
        category: 'salary',
        payee: 'Monthly salary',
      ),
    );
    s.saveTransaction(
      tx(
        TxKind.expense,
        6500000,
        'bank',
        DateTime(2026, 12 - m, 2),
        category: 'home',
        payee: 'Rent',
      ),
    );
    s.saveTransaction(
      tx(
        TxKind.expense,
        2150000 + m * 310000,
        'card',
        DateTime(2026, 12 - m, 8),
        category: 'groceries',
        payee: 'Keells',
      ),
    );
  }
  s
    ..saveTransaction(
      tx(
        TxKind.expense,
        840000,
        'card',
        d(2026, 12, 12),
        category: 'eating-out',
        payee: 'Ministry of Crab',
      ),
    )
    ..saveTransaction(
      tx(
        TxKind.expense,
        320000,
        'bank',
        d(2026, 12, 19),
        category: 'transport',
        card: 'debit',
        payee: 'PickMe',
      ),
    )
    ..saveTransaction(
      tx(TxKind.transfer, 2000000, 'bank', d(2026, 12, 20), to: 'savings'),
    )
    ..saveTransaction(
      tx(
        TxKind.expense,
        129900,
        'card',
        d(2026, 11, 28),
        category: 'fun',
        payee: 'Netflix',
      ),
      repeat: Repeat.monthly,
    )
    ..saveTransaction(
      tx(
        TxKind.expense,
        195000,
        'cash',
        d(2026, 12, 23),
        category: 'eating-out',
        payee: 'Lunch',
      ),
    )
    ..setBudget('groceries', 2500000)
    ..setBudget('eating-out', 900000)
    ..setBudget('transport', 1500000)
    ..setSetting('reminders', const ReminderChoice(on: true).toJson())
    ..saveLoan(
      Loan(
        id: 'nimal',
        name: 'Nimal',
        lent: true,
        opening: 1500000,
        createdAt: 1,
        due: d(2026, 12, 30),
        note: 'For the bike repair',
      ),
    )
    ..saveLoan(
      const Loan(
        id: 'sis',
        name: 'My sister',
        lent: false,
        opening: -4000000,
        createdAt: 2,
      ),
    )
    ..saveTransaction(
      Tx(
        id: 'nimal-1',
        kind: TxKind.loan,
        amount: 500000,
        accountId: 'bank',
        date: d(2026, 12, 18),
        payee: 'Nimal',
        createdAt: 1,
        loanId: 'nimal',
      ),
    )
    ..saveGoal(
      Goal(
        id: 'laptop',
        name: 'New laptop',
        target: 35000000,
        createdAt: 1,
        due: d(2027, 6, 1),
      ),
    )
    ..addToGoal('laptop', 12000000);
  return s;
}

void main() {
  setUpAll(loadFonts);

  Future<void> start(
    WidgetTester tester,
    MoneyStore store, {
    double scale = 1,
  }) async {
    tester.view.physicalSize = const Size(360, 780) * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('walletwise/privacy'),
      (_) async => null,
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('all'),
        child: WalletWiseApp(store: store),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull, reason: name);
    if (shots == null) return;
    await tester.runAsync(() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const Key('all')),
      );
      final image = await boundary.toImage(pixelRatio: 1.5);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
    });
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('a new person can set up and record spending', (tester) async {
    final store = newStore(bare: true);
    await start(tester, store);
    await shoot(tester, '00-welcome');
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    await shoot(tester, '01-empty');
    await tester.tap(find.text('Add an account'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Name'), 'My bank');
    await tester.enterText(field('Balance now'), '5,000');
    await tester.tap(find.widgetWithText(FilledButton, 'Add account'));
    await tester.pumpAndSettle();
    expect(store.netPosition, 500000);

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount'), findsOneWidget);
    await tester.enterText(field('Amount'), '1250.50');
    await tester.tap(find.text('Category (optional)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Type your own, or search'),
      'Groceries',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make “Groceries”'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    expect(store.netPosition, 374950);
    final made = store.transactions.single.categoryId;
    expect(store.category(made)?.name, 'Groceries');
    expect(find.textContaining('3,749.50'), findsWidgets);
  });

  testWidgets('the balance after each activity can be hidden', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    final cash = store.balance(store.account('cash')!);
    final note = find.text('Balance ${store.currency.format(cash)}');
    expect(note, findsOneWidget);
    store.setSetting('balance_after', '0');
    await tester.pumpAndSettle();
    expect(note, findsNothing);
  });

  testWidgets('a new category can be made with its own icon', (tester) async {
    final store = newStore(bare: true)
      ..setSetting('onboarded', '1')
      ..saveAccount(bank);
    await start(tester, store);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category (optional)'));
    await tester.pumpAndSettle();
    await shoot(tester, '02-pick-empty');
    await tester.tap(find.text('New category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Boat');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Boat'), findsOneWidget);
  });

  testWidgets('categories can be made and changed while adding', (
    tester,
  ) async {
    final store = sampleStore();
    final before = store.transactions.length;
    await start(tester, store);
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Amount'), '900');
    await tester.tap(find.text('Category (optional)'));
    await tester.pumpAndSettle();
    await shoot(tester, '02-pick-category');
    await tester.tap(find.byTooltip('Add a subcategory in Eating out'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'New subcategory in Eating out'),
      'Lunch out',
    );
    await tester.pumpAndSettle();
    await shoot(tester, '02-new-subcategory');
    await tester.tap(find.text('Make “Lunch out”'));
    await tester.pumpAndSettle();
    expect(find.text('Eating out: Lunch out'), findsOneWidget);
    final lunch = store.categories.singleWhere((c) => c.name == 'Lunch out');
    expect(lunch.parentId, 'eating-out');
    await shoot(tester, '02-new-category');

    await tester.tap(find.text('Eating out: Lunch out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final handles = find.byIcon(Icons.drag_handle);
    final first = store.categories.first;
    await tester.timedDrag(
      handles.first,
      const Offset(0, 80),
      const Duration(milliseconds: 600),
    );
    await tester.pumpAndSettle();
    expect(store.categories.first, isNot(first));
    await shoot(tester, '02-categories');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(180, 40));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle();
    expect(store.transactions.length, before + 1);
    expect(store.transactions.where((t) => t.categoryId == lunch.id).length, 1);
    // The statistics count it in both.
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const Statistics()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eating out').last);
    await tester.pumpAndSettle();
    await shoot(tester, '02-subcategory-statistics');
    expect(find.text('Lunch out'), findsOneWidget);
    expect(find.text('No subcategory'), findsOneWidget);
  });

  testWidgets('subcategories are made inside their category', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const Categories()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Family'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    for (final name in ['Father', 'Mother']) {
      await tester.tap(find.text('Add subcategory'));
      await tester.pumpAndSettle();
      expect(find.text('New subcategory in Family'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), name);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
    }
    String id(String name) =>
        store.categories.singleWhere((c) => c.name == name).id;
    expect(store.parents[id('Father')], 'family');
    for (final (amount, category) in [
      (500000, id('Father')),
      (300000, id('Mother')),
      (100000, 'family'),
    ]) {
      store.saveTransaction(
        tx(TxKind.expense, amount, 'bank', d(2026, 12, 22), category: category),
      );
    }
    await tester.pumpAndSettle();
    for (final amount in [500000, 300000, 100000, 900000]) {
      expect(find.text(store.currency.format(amount)), findsOneWidget);
    }
    await shoot(tester, '02-inside-family');
    nav.pop();
    await tester.pumpAndSettle();
    nav.pop();
    await tester.pumpAndSettle();

    // Choosing one while adding goes through the category too.
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Category (optional)'));
    await tester.pumpAndSettle();
    expect(find.text('Father, Mother'), findsOneWidget);
    await tester.ensureVisible(find.text('Family'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Family'));
    await tester.pumpAndSettle();
    expect(find.text('Just Family'), findsOneWidget);
    await shoot(tester, '02-pick-inside');
    await tester.tap(find.text('Father'));
    await tester.pumpAndSettle();
    expect(find.text('Family: Father'), findsOneWidget);
  });

  testWidgets('statistics show each category and its transactions', (
    tester,
  ) async {
    final store = sampleStore();
    await start(tester, store);
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Statistics'), 200);
    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    final spent = spendingByCategory(store.transactions, store.month());
    final page = find.byType(Statistics);
    for (final e in spent.entries) {
      expect(
        find.descendant(
          of: page,
          matching: find.text(store.category(e.key)!.name),
        ),
        findsOneWidget,
      );
    }
    await tester.tap(find.byTooltip('Earlier'));
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Groceries').last);
    await tester.tap(find.text('Groceries').last);
    await tester.pumpAndSettle();
    expect(find.text('Last six months'), findsOneWidget);
  });

  testWidgets('the currency can change for new transactions only', (
    tester,
  ) async {
    final store = sampleStore();
    await start(tester, store);
    final net = store.netPosition;
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('US dollar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Only new transactions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Change currency'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a rate such as 300'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '300');
    await tester.pumpAndSettle();
    await shoot(tester, '03-currency');
    await tester.tap(find.text('Change currency'));
    await tester.pumpAndSettle();
    expect(store.currency.code, 'USD');
    expect(store.netPosition, closeTo(net / 300, 3));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect((store.currency.code, store.netPosition), ('LKR', net));

    store.changeCurrency(
      Currency.byCode('USD'),
      rate: 1 / 300,
      keepOriginals: true,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await shoot(tester, '04-activity-usd');
  });

  testWidgets('a picture and a name show on the home screen', (tester) async {
    final store = sampleStore();
    final photo = await tester.runAsync(
      () async => squarePhoto(
        await File('web/icons/Icon-512.png').readAsBytes(),
        side: 64,
      ),
    );
    store.photo = photo;
    await start(tester, store);
    await tester.tap(find.text('Wallet Wise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Dana');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Dana'), findsOneWidget);
    await tester.runAsync(
      () => precacheImage(
        MemoryImage(store.photo!),
        tester.element(find.text('Dana')),
      ),
    );
    await tester.pumpAndSettle();
    await shoot(tester, '05-profile');
  });

  testWidgets('a category can have its own color', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    Navigator.of(tester.element(find.byType(Overview)))
        .push(MaterialPageRoute<void>(builder: (_) => const Categories()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bills'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit category'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pink'));
    await tester.pumpAndSettle();
    await shoot(tester, '06-color');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(store.category('bills')!.color, 'pink');
    await shoot(tester, '07-colored');
  });

  testWidgets('a file layout can be made and is remembered', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const Exports()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New layout'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save without sharing'));
    await tester.pumpAndSettle();
    expect(find.text('Give your file a name'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'For my accountant');
    await tester.tap(find.text('Excel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    await shoot(tester, 'export-columns');
    await tester.tap(find.bySemanticsLabel('Show Category'));
    await tester.tap(find.byTooltip('Rename Name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Shop');
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Date, Shop, Account, Amount'), findsOneWidget);
    await tester.tap(find.byTooltip('Save without sharing'));
    await tester.pumpAndSettle();
    expect(find.text('For my accountant'), findsOneWidget);
    expect(store.exports.last.format, ExportFormat.excel);
  });

  testWidgets('activity turns a month at a time', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    final spent = flowIn(store.transactions, store.month(1)).expense;
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('November 2026'), findsOneWidget);
    expect(find.text(store.currency.format(spent)), findsOneWidget);
    await tester.tap(find.text('Income'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly salary'), findsOneWidget);
    await tester.tap(find.text('Everything'));
    await tester.tap(find.text('Expenses'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly salary'), findsNothing);
    expect(find.text('Rent'), findsOneWidget);
    // A search looks beyond this month.
    await tester.enterText(find.byType(TextField), 'ministry');
    await tester.pumpAndSettle();
    expect(find.text('Ministry of Crab'), findsOneWidget);
  });

  testWidgets('the menu bar follows the person', (tester) async {
    final store = sampleStore()..setSetting('tabs', 'reports,overview');
    await start(tester, store);
    expect(find.text('New report'), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(2));
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('See all'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(Overview),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.byType(Activity), findsOneWidget);

    store.setSetting('tabs', 'overview');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsNothing);
  });

  test('text is readable in every theme', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return (max(x, y) + .05) / (min(x, y) + .05);
    }

    for (final accent in Accent.values) {
      for (final mode in Brightness.values) {
        final s = accent.shades(mode);
        for (final (name, text, ground, least) in [
          ('text on the page', s.ink, s.page, 7.0),
          ('text on a panel', s.ink, s.card, 7.0),
          ('text on a chosen chip', s.ink, s.tint, 7.0),
          ('quiet text on the page', s.quiet, s.page, 4.5),
          ('quiet text on a panel', s.quiet, s.card, 4.5),
          ('links on the page', s.accentInk, s.page, 4.5),
          ('links on a panel', s.accentInk, s.card, 4.5),
          ('icons in a bubble', s.accentInk, s.tint, 4.5),
          ('income', s.positive, s.card, 4.5),
          ('warnings', s.warn, s.card, 4.5),
          ('alerts', s.alert, s.card, 4.5),
          ('field outlines', s.fieldLine, s.card, 3.0),
          ('spending bars', s.moneyOut, s.card, 3.0),
          ('buttons, light end', Brand.midnight, accent.soft, 4.5),
          ('buttons, strong end', Brand.midnight, accent.strong, 4.5),
          ('headers', Colors.white, accent.deep, 7.0),
          ('header labels', const Color(0xFFC3CFE0), accent.deep, 4.5),
          ('menu bar', const Color(0xFFB4C0D4), accent.base, 4.5),
        ]) {
          expect(
            contrast(text, ground),
            greaterThanOrEqualTo(least),
            reason: '${accent.label}, ${mode.name}: $name',
          );
        }
      }
    }
  });

  testWidgets('a theme can be picked', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    for (final mode in ['light', 'dark']) {
      store.setSetting('theme', mode);
      for (final a in Accent.values) {
        store.setSetting('accent', a.name);
        await tester.pumpAndSettle();
        await shoot(tester, 'theme-$mode-${a.name}');
      }
    }
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ocean'));
    await tester.pumpAndSettle();
    expect(store.accentName, 'ocean');
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(store.themeName, 'light');
  });

  testWidgets('the home screen switches between light and dark', (
    tester,
  ) async {
    final store = sampleStore();
    await start(tester, store);
    await tester.tap(find.byTooltip('Dark mode'));
    await tester.pumpAndSettle();
    expect(store.themeName, 'dark');
    await tester.tap(find.byTooltip('Light mode'));
    await tester.pumpAndSettle();
    expect(store.themeName, 'light');
  });

  testWidgets('paying a card fills in what is due', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    final owed = store.totalOwe,
        due = store.statusOf(store.account('card')!).due;
    expect(due, greaterThan(0));
    await tester.tap(find.text('Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Visa Platinum'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pay card'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add transfer'));
    await tester.pumpAndSettle();
    expect(store.totalOwe, owed - due);
    expect(store.statusOf(store.account('card')!).due, 0);
  });

  testWidgets('deleting can be undone', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    final before = store.netPosition;
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(store.netPosition, before + 195000);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.netPosition, before);
  });

  testWidgets('the home screen shows only what was chosen', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    expect(find.text('This month'), findsOneWidget);
    store.setSetting('home', 'accounts');
    await tester.pumpAndSettle();
    expect(find.text('This month'), findsNothing);
    expect(find.text('Rainy day'), findsOneWidget);
  });

  testWidgets('the lock covers everything until opened', (tester) async {
    final store = sampleStore()..setSetting('lock', '1');
    var answer = UnlockResult.refused;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('walletwise/privacy'),
      (_) async => null,
    );
    await tester.pumpWidget(
      Money(
        store: store,
        child: MaterialApp(
          theme: moneyTheme(Brightness.light),
          home: LockGate(ask: (_) async => answer, child: const Text('Secret')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Wallet Wise is locked'), findsOneWidget);
    answer = UnlockResult.unlocked;
    await tester.tap(find.text('Unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Wallet Wise is locked'), findsNothing);
  });

  const statement = [
    ['Date', 'Description', 'Debit', 'Credit', 'Category'],
    ['01/12/2026', 'Rent', '65,000.00', '', 'Rent & home'],
    ['02/12/2026', 'Rent', '65,000.00', '', 'Rent & home'],
    ['20/12/2026', 'Tea shop', '450.00', '', 'Snacks'],
    ['21/12/2026', 'Refund', '', '1,200.00', ''],
    ['Total', '', '130,450.00', '1,200.00', ''],
  ];

  testWidgets('lend money and get a part back', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    final before = store.balance(store.account('cash')!);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(MaterialPageRoute<void>(builder: (_) => const Loans()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1000');
    await tester.enterText(find.byType(TextFormField).at(1), 'Kamal');
    await tester.scrollUntilVisible(
      find.widgetWithText(FilledButton, 'Add'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(store.balance(store.account('cash')!), before - 100000);
    await tester.tap(find.text('Kamal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('They paid me'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '400');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Kamal owes you'), findsOneWidget);
    expect(find.text('Rs\u00A0600.00'), findsOneWidget);
  });

  testWidgets('import leaves out what is already there, and can be undone', (
    tester,
  ) async {
    final store = sampleStore();
    await start(tester, store);
    final count = store.transactions.length;
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => ImportPage(statement, account: store.account('bank')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 3'));
    await tester.pumpAndSettle();
    expect(store.transactions, hasLength(count + 3));
    expect(store.categories.any((c) => c.name == 'Snacks'), isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(store.transactions, hasLength(count));
    expect(store.categories.any((c) => c.name == 'Snacks'), isFalse);
  });

  Future<void> tour(
    WidgetTester tester,
    MoneyStore store,
    String prefix,
  ) async {
    await shoot(tester, '$prefix-overview');
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await shoot(tester, '$prefix-overview2');
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await shoot(tester, '$prefix-overview3');
    for (final tab in ['Activity', 'Accounts', 'Plan', 'Reports']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      await shoot(tester, '$prefix-${tab.toLowerCase()}');
      if (tab == 'Plan') {
        await tester.drag(find.byType(ListView).last, const Offset(0, -500));
        await tester.pumpAndSettle();
        await shoot(tester, '$prefix-plan2');
      }
      if (tab == 'Reports') {
        for (var i = 2; i < 6; i++) {
          await tester.drag(
            find.byType(ListView).last,
            const Offset(0, -560),
            warnIfMissed: false,
          );
          await tester.pumpAndSettle();
          await shoot(tester, '$prefix-reports$i');
        }
      }
    }
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    for (final (name, screen) in <(String, Widget)>[
      ('expense', const TransactionForm()),
      ('transfer', const TransactionForm(kind: TxKind.transfer)),
      ('card', const AccountDetail('card')),
      ('bank', const AccountDetail('bank')),
      ('insights', const Insights()),
      ('statistics', const Statistics()),
      (
        'category-statistics',
        CategoryStatistics(
          'groceries',
          income: false,
          period: store.month(),
          title: 'December 2026',
        ),
      ),
      ('report', const ReportView('spending')),
      ('report-form', const ReportForm()),
      ('exports', const Exports()),
      ('export-form', ExportForm(existing: store.exports.first)),
      ('account-form', AccountForm(existing: store.account('card'))),
      ('settings', const Settings()),
      ('categories', const Categories()),
      ('category-page', const CategoryPage('groceries')),
      ('currency', ChangeCurrency(Currency.byCode('USD'))),
      ('home-parts', const CustomizeHome()),
      ('menu-bar', const CustomizeTabs()),
      ('profile', const Profile()),
      ('themes', const Themes()),
      ('privacy', const PrivacyPolicy()),
      ('loans', const Loans()),
      ('loan', const LoanDetail('nimal')),
      ('loan-form', const LoanForm()),
      ('loan-payment', const LoanPayment('nimal', moneyIn: true, amount: 5)),
      ('goal', const GoalDetail('laptop')),
      ('goal-form', const GoalForm()),
      ('reminders', const RemindersPage()),
      ('import', const ImportPage(statement)),
    ]) {
      nav.push(MaterialPageRoute<void>(builder: (_) => screen));
      await tester.pumpAndSettle();
      await shoot(tester, '$prefix-$name');
      if (name == 'import' || name == 'reminders') {
        await tester.drag(find.byType(ListView).last, const Offset(0, -900));
        await tester.pumpAndSettle();
        await shoot(tester, '$prefix-${name}2');
      }
      nav.pop();
      await tester.pumpAndSettle();
    }
  }

  testWidgets('every screen fits, light', (tester) async {
    final store = sampleStore();
    await start(tester, store);
    await tour(tester, store, 'light');
  });

  testWidgets('every screen fits, dark', (tester) async {
    final store = sampleStore()
      ..setSetting('theme', 'dark')
      ..setSetting('accent', 'violet')
      ..setSetting('month_start', '25');
    await start(tester, store);
    await tour(tester, store, 'dark');
  });

  testWidgets('every screen fits, large text', (tester) async {
    final store = sampleStore();
    await start(tester, store, scale: 1.6);
    await tour(tester, store, 'large');
  });
}
