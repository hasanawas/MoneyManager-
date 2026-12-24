import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' hide Category;

import '../core/dates.dart';
import '../core/money.dart';
import 'calc.dart';
import 'database.dart';
import 'export.dart';
import 'models.dart';
import 'report.dart';

final _random = Random.secure();

String newId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

/// One piece of text in a CSV file.
String csvCell(String s) {
  // A leading = + - @ would run as a formula in a spreadsheet.
  final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(s) ? "'$s" : s;
  return '"${safe.replaceAll('"', '""')}"';
}

/// The mark at the start makes Excel read accented letters correctly.
List<int> csvBytes(String csv) => [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)];

/// Everything the screens show. Reads come from memory; each change is written
/// to the database first, then reloaded, so the two can't drift apart.
class MoneyStore extends ChangeNotifier {
  MoneyStore(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    if (_db.all('categories').isEmpty) {
      _db.atomically(() {
        for (final c in Category.defaults) {
          _db.put('categories', c.toMap());
        }
      });
    }
    _load();
    _dropReadyMade();
    postDueRecurring();
  }

  final MoneyDatabase _db;
  final DateTime Function() _clock;

  List<Account> accounts = [];
  List<Category> categories = [];

  /// Each subcategory's id to the id of the category it's in.
  Map<String, String> parents = {};

  /// Newest first.
  List<Tx> transactions = [];
  Map<String, int> budgets = {};
  List<Recurring> recurring = [];

  /// Open ones first, then by the day they're due.
  List<Loan> loans = [];
  Map<String, int> _loanBalances = {};

  /// Oldest first.
  List<Goal> goals = [];

  /// Newest first.
  List<GoalEntry> goalEntries = [];
  Map<String, String> _settings = {};
  Map<String, int> _balances = {};

  /// The balance each transaction left, by its id and the account's.
  Map<(String, String), int> _after = {};

  DateTime get today => dayOf(_clock());

  /// The current month, or an earlier one, as the person counts months.
  Period month([int back = 0]) =>
      moneyMonth(today, startDay: monthStart, back: back);

  void _load() {
    accounts = _db.all('accounts').map(Account.fromMap).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    transactions = _db.all('transactions').map(Tx.fromMap).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
      });
    budgets = {
      for (final m in _db.all('budgets')) m['id'] as String: m['amount'] as int,
    };
    recurring = _db.all('recurring').map(Recurring.fromMap).toList()
      ..sort((a, b) => a.next.compareTo(b.next));
    _settings = {
      for (final m in _db.all('settings'))
        m['id'] as String: m['value'] as String,
    };
    final order = _settings['category_order']?.split(',') ?? const [];
    int place(Category c) {
      final i = order.indexOf(c.id);
      return i < 0 ? order.length : i;
    }

    // The person's own order, then by name, with "Other" always last.
    final all = _db.all('categories').map(Category.fromMap).toList()
      ..sort((a, b) {
        if (a.isFallback != b.isFallback) return a.isFallback ? 1 : -1;
        final byPlace = place(a).compareTo(place(b));
        if (byPlace != 0) return byPlace;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    // Each category is followed by its parts.
    categories = [
      for (final c in all)
        if (c.parentId == null) ...[c, ...all.where((s) => s.parentId == c.id)],
    ];
    parents = {for (final c in categories) c.id: ?c.parentId};
    _balances = {for (final a in accounts) a.id: a.openingBalance};
    for (final t in transactions) {
      _balances[t.accountId] =
          _balances[t.accountId]! + t.effectOn(t.accountId);
      if (t.toAccountId case final to?) {
        _balances[to] = _balances[to]! + t.effectOn(to);
      }
    }
    final running = {..._balances};
    _after = {};
    for (final t in transactions) {
      for (final id in {t.accountId, ?t.toAccountId}) {
        _after[(t.id, id)] = running[id]!;
        running[id] = running[id]! - t.effectOn(id);
      }
    }
    final everyLoan = _db.all('loans').map(Loan.fromMap).toList();
    _loanBalances = {for (final l in everyLoan) l.id: l.opening};
    for (final t in transactions) {
      if (t.loanId case final id?) {
        _loanBalances[id] = _loanBalances[id]! - t.amount;
      }
    }
    final never = DateTime(9999);
    loans = everyLoan
      ..sort((a, b) {
        if (isOpen(a) != isOpen(b)) return isOpen(a) ? -1 : 1;
        final byDue = (a.due ?? never).compareTo(b.due ?? never);
        return byDue != 0 ? byDue : b.createdAt.compareTo(a.createdAt);
      });
    goals = _db.all('goals').map(Goal.fromMap).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    goalEntries = _db.all('goal_entries').map(GoalEntry.fromMap).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
      });
  }

  void _change(void Function() work) {
    _db.atomically(work);
    _load();
    notifyListeners();
  }

  // Lookups

  Account? account(String? id) => accounts.where((a) => a.id == id).firstOrNull;
  Category? category(String? id) =>
      categories.where((c) => c.id == id).firstOrNull;

  /// With the category it's in, such as `Food: Lunch`. Empty if there's none.
  String categoryName(String? id) {
    final c = category(id);
    final parent = category(c?.parentId);
    return parent == null ? c?.name ?? '' : '${parent.name}: ${c!.name}';
  }

  Iterable<Category> partsOf(String id) =>
      categories.where((c) => c.parentId == id);

  /// Spent on a category this month, its parts included.
  int spentOn(String id) => transactions
      .where(
        (t) =>
            t.kind == TxKind.expense &&
            (t.categoryId == id || parents[t.categoryId] == id) &&
            month().contains(t.date),
      )
      .fold(0, (sum, t) => sum + t.amount);

  /// Made ready by an older version of the app, and never used.
  Iterable<Category> get unusedCategories => categories.where(
    (c) =>
        !c.isFallback &&
        partsOf(c.id).isEmpty &&
        !budgets.containsKey(c.id) &&
        !transactions.any((t) => t.categoryId == c.id) &&
        !recurring.any((r) => r.template.categoryId == c.id),
  );

  /// Takes away, once, the ready-made categories the person never used or
  /// changed. Everyone makes their own now.
  void _dropReadyMade() {
    if (_settings['own_categories'] == '1') return;
    final chosen = {
      for (final r in reports) ...r.categories,
      for (final e in exports) ...e.categories,
    };
    final gone = unusedCategories
        .where(
          (c) =>
              Category.readyMade[c.id] == c.name &&
              c.color == null &&
              c.parentId == null &&
              !chosen.contains(c.id),
        )
        .toList();
    _change(() {
      for (final c in gone) {
        _db.remove('categories', c.id);
      }
      _db.put('settings', {'id': 'own_categories', 'value': '1'});
    });
  }

  Tx? transaction(String id) =>
      transactions.where((t) => t.id == id).firstOrNull;

  /// For a debit card, the balance of the account it spends from.
  int balance(Account a) =>
      _balances[a.isDebitCard ? a.linkedAccountId : a.id] ?? 0;

  /// What [accountId] held right after [t]. Null if [t] never touched it.
  int? balanceAfter(Tx t, String accountId) => _after[(t.id, accountId)];

  Iterable<Account> get activeAccounts => accounts.where((a) => !a.archived);
  Iterable<Account> get moneyAccounts =>
      activeAccounts.where((a) => a.holdsMoney);
  Iterable<Account> get creditCards => activeAccounts.where((a) => a.isCredit);

  /// Money others owe the person counts as theirs, and what they borrowed as
  /// a debt. Without that, lending would look like losing money.
  int get totalHave => _total(positive: true) + owedToYou;
  int get totalOwe => youBorrowed - _total(positive: false);
  int get netPosition => totalHave - totalOwe;

  int _total({required bool positive}) => moneyAccounts
      .map(balance)
      .where((b) => positive ? b > 0 : b < 0)
      .fold(0, (a, b) => a + b);

  /// What's still open on [l]: positive when they owe the person.
  int loanBalance(Loan l) => l.settled ? 0 : _loanBalances[l.id] ?? 0;
  bool isOpen(Loan l) => loanBalance(l) != 0;
  Loan? loan(String? id) => loans.where((l) => l.id == id).firstOrNull;

  int get owedToYou =>
      loans.map(loanBalance).where((b) => b > 0).fold(0, (a, b) => a + b);
  int get youBorrowed =>
      -loans.map(loanBalance).where((b) => b < 0).fold(0, (a, b) => a + b);

  Goal? goal(String id) => goals.where((g) => g.id == id).firstOrNull;
  Iterable<GoalEntry> entriesOf(String goalId) =>
      goalEntries.where((e) => e.goalId == goalId);
  int savedFor(String goalId) =>
      entriesOf(goalId).fold(0, (sum, e) => sum + e.amount);

  /// What to put aside each month to have it all in time. Null without a date,
  /// or once there's nothing left to save or no time left.
  int? monthlyFor(Goal g) {
    final left = g.target - savedFor(g.id);
    if (g.due == null || left <= 0 || !g.due!.isAfter(today)) return null;
    final months = (g.due!.year - today.year) * 12 + g.due!.month - today.month;
    return (left / max(1, months)).ceil();
  }

  CardStatus statusOf(Account card) => cardStatus(card, transactions, today);

  bool isUsed(String accountId) =>
      transactions.any((t) => t.touches(accountId)) ||
      recurring.any((r) => r.template.touches(accountId)) ||
      accounts.any((a) => a.linkedAccountId == accountId);

  /// The account used last, to save a tap on the next entry.
  Account? get lastUsedAccount {
    for (final t in transactions) {
      if (t.kind == TxKind.adjustment || t.kind == TxKind.loan) continue;
      final a = account(t.cardId ?? t.accountId);
      if (a != null && !a.archived) return a;
    }
    return activeAccounts.firstOrNull;
  }

  /// Where money for [to] came from last time, or else the fullest account.
  Account? usualPayerOf(Account to) {
    for (final t in transactions) {
      if (t.kind != TxKind.transfer || t.toAccountId != to.id) continue;
      final a = account(t.accountId);
      if (a != null && !a.archived) return a;
    }
    final others =
        moneyAccounts.where((a) => a.id != to.id && !a.isCredit).toList()
          ..sort((a, b) => balance(b).compareTo(balance(a)));
    return others.firstOrNull;
  }

  // Changes

  void saveAccount(Account a) => _change(() => _db.put('accounts', a.toMap()));

  void deleteAccount(String id) {
    if (isUsed(id)) throw StateError('Account is in use');
    _change(() => _db.remove('accounts', id));
  }

  /// [fee] is recorded as its own expense, so it shows up in spending.
  void saveTransaction(Tx t, {int fee = 0, Repeat? repeat}) => _change(() {
    _db.put('transactions', t.toMap());
    if (fee > 0) {
      _db.put(
        'transactions',
        Tx(
          id: newId(),
          kind: TxKind.expense,
          amount: fee,
          accountId: t.accountId,
          categoryId: categories.any((c) => c.id == 'fees')
              ? 'fees'
              : Category.otherExpense,
          date: t.date,
          payee: 'Transfer fee',
          createdAt: t.createdAt + 1,
        ).toMap(),
      );
    }
    if (repeat != null) {
      _db.put(
        'recurring',
        Recurring(
          id: newId(),
          template: t,
          repeat: repeat,
          start: t.date,
          done: 1,
        ).toMap(),
      );
      _postDue();
    }
  });

  void deleteTransaction(String id) =>
      _change(() => _db.remove('transactions', id));

  /// Records the difference between the real balance and the one shown.
  void updateBalance(Account a, int actual) {
    final difference = actual - balance(a);
    if (difference == 0) return;
    saveTransaction(
      Tx(
        id: newId(),
        kind: TxKind.adjustment,
        amount: difference,
        accountId: a.id,
        date: today,
        createdAt: _clock().millisecondsSinceEpoch,
      ),
    );
  }

  /// [first] is the money that changed hands when it was made, if an account
  /// shows it.
  void saveLoan(Loan l, {Tx? first}) => _change(() {
    _db.put('loans', l.toMap());
    for (final t in transactions.where((t) => t.loanId == l.id)) {
      _db.put('transactions', {...t.toMap(), 'payee': l.name});
    }
    if (first != null) _db.put('transactions', first.toMap());
  });

  /// Its payments go too, so accounts return to what they'd be without it.
  void deleteLoan(String id) => _change(() {
    for (final t in transactions.where((t) => t.loanId == id)) {
      _db.remove('transactions', t.id);
    }
    _db.remove('loans', id);
  });

  void saveGoal(Goal g) => _change(() => _db.put('goals', g.toMap()));

  void deleteGoal(String id) => _change(() {
    for (final e in entriesOf(id).toList()) {
      _db.remove('goal_entries', e.id);
    }
    _db.remove('goals', id);
  });

  /// [amount] is negative when money is taken out.
  void addToGoal(String goalId, int amount) => _change(
    () => _db.put(
      'goal_entries',
      GoalEntry(
        id: newId(),
        goalId: goalId,
        amount: amount,
        date: today,
        createdAt: _clock().millisecondsSinceEpoch,
      ).toMap(),
    ),
  );

  void saveGoalEntry(GoalEntry e) =>
      _change(() => _db.put('goal_entries', e.toMap()));
  void deleteGoalEntry(String id) =>
      _change(() => _db.remove('goal_entries', id));

  /// Adds many at once, with the categories they need.
  void addAll(List<Tx> txs, List<Category> newCategories) => _change(() {
    for (final c in newCategories) {
      _db.put('categories', c.toMap());
    }
    for (final t in txs) {
      _db.put('transactions', t.toMap());
    }
  });

  /// Takes back what [addAll] added. A category used since then stays.
  void removeAll(List<Tx> txs, List<Category> newCategories) {
    final ids = {for (final t in txs) t.id};
    final used = {
      for (final t in transactions)
        if (!ids.contains(t.id)) t.categoryId,
      for (final r in recurring) r.template.categoryId,
      ...budgets.keys,
      ...parents.values,
    };
    _change(() {
      for (final id in ids) {
        _db.remove('transactions', id);
      }
      for (final c in newCategories) {
        if (!used.contains(c.id)) _db.remove('categories', c.id);
      }
    });
  }

  void saveCategory(Category c) =>
      _change(() => _db.put('categories', c.toMap()));

  /// Moves [c] to position [to] among the categories of its kind.
  void moveCategory(Category c, int to) {
    final ids = [
      for (final other in categories)
        if (other.income == c.income &&
            other.parentId == null &&
            other.id != c.id)
          other.id,
    ]..insert(to, c.id);
    setSetting(
      'category_order',
      [
        ...ids,
        for (final other in categories)
          if (other.income != c.income) other.id,
      ].join(','),
    );
  }

  /// Its transactions move to the category it's in, or else to "Other". Its
  /// own parts are deleted too.
  void deleteCategory(Category c) {
    if (c.isFallback) throw StateError('This category is always needed');
    partsOf(c.id).toList().forEach(deleteCategory);
    final other =
        c.parentId ?? (c.income ? Category.otherIncome : Category.otherExpense);
    final updated = [
      for (final r in reports) r.replacingCategory(c.id, other).toJson(),
    ];
    final layouts = [
      for (final e in exports) e.replacingCategory(c.id, other).toJson(),
    ];
    _change(() {
      _db.put('settings', {'id': 'reports', 'value': jsonEncode(updated)});
      _db.put('settings', {'id': 'exports', 'value': jsonEncode(layouts)});
      for (final t in transactions.where((t) => t.categoryId == c.id)) {
        _db.put('transactions', {...t.toMap(), 'category_id': other});
      }
      for (final r in recurring.where((r) => r.template.categoryId == c.id)) {
        _db.put('recurring', {...r.toMap(), 'category_id': other});
      }
      _db.remove('budgets', c.id);
      _db.remove('categories', c.id);
    });
  }

  void setBudget(String categoryId, int? amount) => _change(() {
    if (amount == null || amount == 0) {
      _db.remove('budgets', categoryId);
    } else {
      _db.put('budgets', {'id': categoryId, 'amount': amount});
    }
  });

  void deleteRecurring(String id) => _change(() => _db.remove('recurring', id));

  void setRecurringPaused(Recurring r, bool paused) {
    var next = r.copyWith(paused: paused);
    // Resuming skips what fell inside the pause instead of adding it all.
    while (!paused && next.next.isBefore(today)) {
      next = next.copyWith(done: next.done + 1);
    }
    _change(() => _db.put('recurring', next.toMap()));
    if (!paused) postDueRecurring();
  }

  /// Adds every repeating transaction that has come due since the last visit.
  void postDueRecurring() {
    if (recurring.any((r) => !r.paused && !r.next.isAfter(today))) {
      _change(_postDue);
    }
  }

  void _postDue() {
    for (final row in _db.all('recurring')) {
      var r = Recurring.fromMap(row);
      if (r.paused) continue;
      while (!r.next.isAfter(today)) {
        _db.put('transactions', {
          ...r.template.toMap(),
          'id': newId(),
          'date': isoDay(r.next),
          'created_at': _clock().millisecondsSinceEpoch,
        });
        r = r.copyWith(done: r.done + 1);
      }
      _db.put('recurring', r.toMap());
    }
  }

  // Settings

  String? setting(String id) => _settings[id];

  bool get onboarded => _settings['onboarded'] == '1';
  Currency get currency => Currency.byCode(_settings['currency'] ?? 'LKR');
  String get themeName => _settings['theme'] ?? 'system';
  bool get lockEnabled => _settings['lock'] == '1';
  bool get hideAmounts => _settings['hide'] == '1';
  bool get showBalances => _settings['balance_after'] != '0';
  int get monthStart =>
      int.tryParse(_settings['month_start'] ?? '')?.clamp(1, 28) ?? 1;
  String get accentName => _settings['accent'] ?? '';

  /// The pages in the menu bar, in order. Null until the person chooses.
  List<String>? get tabs => _settings['tabs']?.split(',');

  String get ownerName => _settings['name'] ?? '';

  /// The person's picture, small and square.
  Uint8List? get photo {
    final text = _settings['photo'] ?? '';
    // Kept while it's the same, so the picture isn't read again on each redraw.
    if (text != _photoText) {
      _photoText = text;
      _photo = text.isEmpty ? null : base64Decode(text);
    }
    return _photo;
  }

  set photo(Uint8List? png) =>
      setSetting('photo', png == null ? '' : base64Encode(png));

  String _photoText = '';
  Uint8List? _photo;

  /// The parts of the home screen that are switched on, in order.
  List<String>? get homeSections => _settings['home']?.split(',');

  List<ReportSpec> get reports => switch (_settings['reports']) {
    final s? => [
      for (final r in jsonDecode(s) as List)
        ReportSpec.fromJson(r as Map<String, Object?>),
    ],
    null => ReportSpec.starters,
  };

  void saveReport(ReportSpec r) {
    final all = reports;
    final at = all.indexWhere((x) => x.id == r.id);
    _saveReports([
      ...all.take(at < 0 ? all.length : at),
      r,
      if (at >= 0) ...all.skip(at + 1),
    ]);
  }

  void deleteReport(String id) =>
      _saveReports(reports.where((r) => r.id != id).toList());

  void _saveReports(List<ReportSpec> all) =>
      setSetting('reports', jsonEncode([for (final r in all) r.toJson()]));

  /// The person's own file layouts.
  List<ExportSpec> get exports => switch (_settings['exports']) {
    final s? => [
      for (final e in jsonDecode(s) as List)
        ExportSpec.fromJson(e as Map<String, Object?>),
    ],
    null => ExportSpec.starters,
  };

  void saveExport(ExportSpec e) {
    final all = exports;
    final at = all.indexWhere((x) => x.id == e.id);
    _saveExports([
      ...all.take(at < 0 ? all.length : at),
      e,
      if (at >= 0) ...all.skip(at + 1),
    ]);
  }

  void deleteExport(String id) =>
      _saveExports(exports.where((e) => e.id != id).toList());

  void _saveExports(List<ExportSpec> all) =>
      setSetting('exports', jsonEncode([for (final e in all) e.toJson()]));

  DateTime? get lastBackup => switch (_settings['last_backup']) {
    final s? => parseDay(s),
    null => null,
  };

  void setSetting(String id, String value) =>
      _change(() => _db.put('settings', {'id': id, 'value': value}));

  /// Moves everything to the currency [to], at [rate] of it for one unit of
  /// the present one. With [keepOriginals], old transactions go on showing
  /// what they were.
  void changeCurrency(
    Currency to, {
    required double rate,
    bool keepOriginals = false,
  }) {
    final from = currency;
    int convert(int minor) => from.convert(minor, to, rate);
    // Rounding must not turn a small payment into nothing.
    int convertTx(Tx t) => switch (convert(t.amount)) {
      0 => t.amount.sign,
      final amount => amount,
    };

    final converted = [
      for (final t in transactions)
        t.worth(
          convertTx(t),
          originalAmount: keepOriginals ? t.originalAmount ?? t.amount : null,
          originalCurrency: keepOriginals
              ? t.originalCurrency ?? from.code
              : null,
        ),
    ];
    final moved = <String, int>{};
    for (final t in converted) {
      for (final id in {t.accountId, ?t.toAccountId}) {
        moved[id] = (moved[id] ?? 0) + t.effectOn(id);
      }
    }
    _change(() {
      for (final t in converted) {
        _db.put('transactions', t.toMap());
      }
      for (final a in accounts) {
        _db.put('accounts', {
          ...a.toMap(),
          // The opening balance takes up the rounding of all transactions, so
          // the balance itself is exact.
          'opening_balance': a.holdsMoney
              ? convert(balance(a)) - (moved[a.id] ?? 0)
              : 0,
          'credit_limit': switch (a.creditLimit) {
            final limit? => convert(limit),
            null => null,
          },
        });
      }
      for (final MapEntry(:key, :value) in budgets.entries) {
        _db.put('budgets', {'id': key, 'amount': max(1, convert(value))});
      }
      for (final r in recurring) {
        final t = r.template;
        _db.put(
          'recurring',
          r.copyWith(template: t.worth(convertTx(t))).toMap(),
        );
      }
      for (final l in loans) {
        final paid = converted
            .where((t) => t.loanId == l.id)
            .fold(0, (sum, t) => sum + t.amount);
        // Like an opening balance, it takes up the rounding.
        final open = convert(_loanBalances[l.id]!);
        _db.put('loans', l.copyWith(opening: open + paid).toMap());
      }
      for (final g in goals) {
        _db.put('goals', g.worth(max(1, convert(g.target))).toMap());
      }
      for (final e in goalEntries) {
        _db.put('goal_entries', e.worth(convert(e.amount)).toMap());
      }
      _db.put('settings', {'id': 'currency', 'value': to.code});
    });
  }

  // Backup

  Map<String, Object?> export() => {
    'format': 1,
    for (final table in MoneyDatabase.tables)
      table: [
        for (final row in _db.all(table))
          // The lock depends on this phone, so it doesn't travel.
          if (!(table == 'settings' && (row['id'] == 'lock'))) row,
      ],
  };

  /// Replaces everything with [data]. Leaves what's there if [data] is bad.
  void import(Map<String, Object?> data) {
    if (data['format'] != 1) {
      throw const FormatException('Made by a newer version of the app');
    }
    // Backups made before there were loans and goals leave those out.
    const newer = {'loans', 'goals', 'goal_entries'};
    List<Map<String, Object?>> rows(String table) =>
        (data[table] as List? ??
                (newer.contains(table)
                    ? const []
                    : throw FormatException('No $table')))
            .map((r) => (r as Map).cast<String, Object?>())
            .toList();

    // Reading every row first rejects anything malformed. Writing the models
    // back, not the raw rows, keeps unknown column names out of the SQL.
    final clean = {
      'accounts': [
        for (final r in rows('accounts')) Account.fromMap(r).toMap(),
      ],
      'categories': [
        for (final r in rows('categories')) Category.fromMap(r).toMap(),
      ],
      'loans': [for (final r in rows('loans')) Loan.fromMap(r).toMap()],
      'goals': [for (final r in rows('goals')) Goal.fromMap(r).toMap()],
      'goal_entries': [
        for (final r in rows('goal_entries')) GoalEntry.fromMap(r).toMap(),
      ],
      'transactions': [
        for (final r in rows('transactions')) Tx.fromMap(r).toMap(),
      ],
      'budgets': [
        for (final r in rows('budgets'))
          {'id': r['id'] as String, 'amount': r['amount'] as int},
      ],
      'recurring': [
        for (final r in rows('recurring')) Recurring.fromMap(r).toMap(),
      ],
      'settings': [
        for (final r in rows('settings'))
          {'id': r['id'] as String, 'value': r['value'] as String},
      ],
    };
    final lock = lockEnabled;
    _change(() {
      _db.clear();
      for (final table in MoneyDatabase.tables) {
        for (final row in clean[table]!) {
          _db.put(table, row);
        }
      }
      if (lock) _db.put('settings', {'id': 'lock', 'value': '1'});
    });
    _dropReadyMade();
    postDueRecurring();
  }

  void eraseAll() => _change(() {
    _db.clear();
    for (final c in Category.defaults) {
      _db.put('categories', c.toMap());
    }
  });

  String toCsv([Iterable<Tx>? only]) {
    String amount(int minor) =>
        '${minor < 0 ? '-' : ''}${currency.number(minor).replaceAll(',', '')}';

    final lines = [
      'Date,Type,Amount (${currency.code}),Account,To account,Card,Category,Name,Note,'
          'Original amount,Original currency',
      for (final t in only ?? transactions)
        [
          isoDay(t.date),
          t.kind.label,
          amount(t.kind == TxKind.expense ? -t.amount : t.amount),
          csvCell(account(t.accountId)?.name ?? ''),
          csvCell(account(t.toAccountId)?.name ?? ''),
          csvCell(account(t.cardId)?.name ?? ''),
          csvCell(categoryName(t.categoryId)),
          csvCell(t.payee),
          csvCell(t.note),
          if (t.originalAmount case final was?)
            Currency.byCode(t.originalCurrency!).editable(was.abs())
          else
            '',
          t.originalCurrency ?? '',
        ].join(','),
    ];
    return '${lines.join('\r\n')}\r\n';
  }
}
