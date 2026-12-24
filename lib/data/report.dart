import '../core/dates.dart';
import 'models.dart';

enum ReportRange {
  thisMonth('This month'),
  lastMonth('Last month'),
  last3Months('Last 3 months'),
  thisYear('This year'),
  lastYear('Last year'),
  allTime('All time'),
  custom('Choose dates');

  const ReportRange(this.label);
  final String label;
}

enum ReportGroup {
  category('Category'),
  account('Account or card'),
  payee('Shop or person'),
  month('Month');

  const ReportGroup(this.label);
  final String label;
}

/// A question about the money that a person can save and ask again.
class ReportSpec {
  const ReportSpec({
    required this.id,
    required this.name,
    this.income = false,
    this.range = ReportRange.thisMonth,
    this.from,
    this.to,
    this.group = ReportGroup.category,
    this.accounts = const {},
    this.categories = const {},
  });

  final String id;
  final String name;

  /// Reports on income rather than spending.
  final bool income;
  final ReportRange range;

  /// Only for [ReportRange.custom].
  final DateTime? from, to;
  final ReportGroup group;

  /// Empty means all.
  final Set<String> accounts, categories;

  static const starters = [
    ReportSpec(id: 'spending', name: 'Spending by category'),
    ReportSpec(
      id: 'places',
      name: 'Where I spend most',
      range: ReportRange.thisYear,
      group: ReportGroup.payee,
    ),
    ReportSpec(
      id: 'income',
      name: 'Income by month',
      income: true,
      range: ReportRange.thisYear,
      group: ReportGroup.month,
    ),
  ];

  ReportSpec replacingCategory(String old, String other) =>
      !categories.contains(old)
      ? this
      : ReportSpec(
          id: id,
          name: name,
          income: income,
          range: range,
          from: from,
          to: to,
          group: group,
          accounts: accounts,
          categories: {...categories.where((c) => c != old), other},
        );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'income': income,
    'range': range.name,
    if (from != null) 'from': isoDay(from!),
    if (to != null) 'to': isoDay(to!),
    'group': group.name,
    'accounts': accounts.toList(),
    'categories': categories.toList(),
  };

  factory ReportSpec.fromJson(Map<String, Object?> m) => ReportSpec(
    id: m['id'] as String,
    name: m['name'] as String,
    income: m['income'] as bool,
    range: ReportRange.values.byName(m['range'] as String),
    from: m['from'] == null ? null : parseDay(m['from'] as String),
    to: m['to'] == null ? null : parseDay(m['to'] as String),
    group: ReportGroup.values.byName(m['group'] as String),
    accounts: {...(m['accounts'] as List).cast<String>()},
    categories: {...(m['categories'] as List).cast<String>()},
  );

  Period period(DateTime today, int monthStart, DateTime? oldest) {
    Period month(int back) =>
        moneyMonth(today, startDay: monthStart, back: back);
    return switch (range) {
      ReportRange.thisMonth => month(0),
      ReportRange.lastMonth => month(1),
      ReportRange.last3Months => Period(month(2).start, month(0).end),
      ReportRange.thisYear => Period(
        DateTime(today.year),
        DateTime(today.year, 12, 31),
      ),
      ReportRange.lastYear => Period(
        DateTime(today.year - 1),
        DateTime(today.year - 1, 12, 31),
      ),
      ReportRange.allTime => Period(oldest ?? today, today),
      ReportRange.custom => Period(from ?? today, to ?? today),
    };
  }
}

class ReportRow {
  ReportRow(this.key);

  /// An id, a payee's name, or the first day of a month, by the grouping.
  final String key;
  int amount = 0;
  int count = 0;
}

class Report {
  const Report(this.period, this.rows, this.transactions);

  final Period period;

  /// Largest first, except months, which run in order.
  final List<ReportRow> rows;
  final List<Tx> transactions;

  int get total => transactions.fold(0, (sum, t) => sum + t.amount);
}

/// [parents] maps each subcategory to its category, which then takes in its
/// amounts, unless [splitCategories] is set.
Report runReport(
  ReportSpec spec,
  List<Tx> txs, {
  required DateTime today,
  int monthStart = 1,
  Map<String, String> parents = const {},
  bool splitCategories = false,
}) {
  final fallback = spec.income ? Category.otherIncome : Category.otherExpense;
  final oldest = txs.isEmpty
      ? null
      : txs.map((t) => t.date).reduce((a, b) => a.isBefore(b) ? a : b);
  final period = spec.period(today, monthStart, oldest);
  final kind = spec.income ? TxKind.income : TxKind.expense;
  final matching = [
    for (final t in txs)
      if (t.kind == kind &&
          period.contains(t.date) &&
          (spec.accounts.isEmpty || spec.accounts.any(t.touches)) &&
          (spec.categories.isEmpty ||
              spec.categories.contains(t.categoryId ?? fallback) ||
              spec.categories.contains(parents[t.categoryId])))
        t,
  ];

  final rows = <String, ReportRow>{};
  // "Keells" and "keells " are one shop; the newest spelling is shown.
  final spelling = <String, String>{};
  for (final t in matching) {
    final key = switch (spec.group) {
      ReportGroup.category =>
        (splitCategories ? null : parents[t.categoryId]) ??
            t.categoryId ??
            fallback,
      ReportGroup.account => t.cardId ?? t.accountId,
      ReportGroup.payee => spelling.putIfAbsent(
        t.payee.trim().toLowerCase(),
        () => t.payee.trim(),
      ),
      ReportGroup.month => isoDay(
        moneyMonth(t.date, startDay: monthStart).start,
      ),
    };
    (rows[key] ??= ReportRow(key))
      ..amount += t.amount
      ..count += 1;
  }
  final sorted = rows.values.toList()
    ..sort(
      (a, b) => spec.group == ReportGroup.month
          ? a.key.compareTo(b.key)
          : b.amount.compareTo(a.amount),
    );
  return Report(period, sorted, matching);
}
