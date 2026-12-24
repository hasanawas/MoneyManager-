import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';

import '../core/dates.dart';
import 'models.dart';
import 'report.dart';
import 'store.dart';

enum ExportFormat {
  pdf('PDF', 'pdf', 'application/pdf'),
  excel(
    'Excel',
    'xlsx',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  ),
  word(
    'Word',
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  csv('CSV', 'csv', 'text/csv');

  const ExportFormat(this.label, this.extension, this.mime);
  final String label, extension, mime;

  /// Made of pages, with room for a logo.
  bool get paged => this == pdf || this == word;
}

enum ExportColumn {
  date('Date', 1.5),
  kind('Type', 1.3),
  payee('Name', 2.2),
  category('Category', 1.8),
  account('Account', 1.8),
  toAccount('To account', 1.8),
  card('Card', 1.6),
  note('Note', 2.4),
  amount('Amount', 1.7),
  moneyIn('Money in', 1.7),
  moneyOut('Money out', 1.7);

  const ExportColumn(this.label, this.width);
  final String label;

  /// Its share of the page, beside the other columns.
  final double width;

  bool get isMoney => this == amount || this == moneyIn || this == moneyOut;
}

const exportColors = {
  'Navy': 0xFF101D35,
  'Green': 0xFF047857,
  'Teal': 0xFF0F6F7C,
  'Blue': 0xFF1D5FA8,
  'Violet': 0xFF6440C4,
  'Pink': 0xFFAD2F74,
  'Red': 0xFFB3362E,
  'Orange': 0xFFA34A0B,
  'Black': 0xFF1F1F1F,
};

/// How dates can be written. Excel understands the same patterns.
const exportDates = ['d MMM yyyy', 'dd/MM/yyyy', 'MM/dd/yyyy', 'yyyy-MM-dd'];

/// A file layout a person can save and use again.
class ExportSpec {
  const ExportSpec({
    required this.id,
    required this.name,
    this.format = ExportFormat.pdf,
    this.range = ReportRange.thisMonth,
    this.from,
    this.to,
    this.kinds = const {TxKind.expense, TxKind.income, TxKind.transfer},
    this.accounts = const {},
    this.categories = const {},
    this.columns = const [
      ExportColumn.date,
      ExportColumn.payee,
      ExportColumn.category,
      ExportColumn.account,
      ExportColumn.amount,
    ],
    this.labels = const {},
    this.group,
    this.oldestFirst = true,
    this.totals = true,
    this.heading = '',
    this.logo = '',
    this.color = 0xFF101D35,
    this.dates = 'd MMM yyyy',
    this.letter = false,
    this.landscape = false,
  });

  final String id;

  /// Also the title at the top of the file.
  final String name;
  final ExportFormat format;
  final ReportRange range;

  /// Only for [ReportRange.custom].
  final DateTime? from, to;
  final Set<TxKind> kinds;

  /// Empty means all.
  final Set<String> accounts, categories;
  final List<ExportColumn> columns;

  /// The person's own column names, where they changed them.
  final Map<ExportColumn, String> labels;
  final ReportGroup? group;
  final bool oldestFirst, totals;

  /// A person's or business's name, above the title.
  final String heading;

  /// A small PNG in base64, or empty.
  final String logo;
  final int color;
  final String dates;

  /// US Letter paper instead of A4.
  final bool letter;
  final bool landscape;

  Uint8List? get logoPng => logo.isEmpty ? null : base64Decode(logo);
  String labelOf(ExportColumn c) => labels[c] ?? c.label;

  static const starters = [
    ExportSpec(
      id: 'statement',
      name: 'Monthly statement',
      group: ReportGroup.category,
    ),
    ExportSpec(
      id: 'everything',
      name: 'All transactions',
      format: ExportFormat.excel,
      range: ReportRange.allTime,
      kinds: {...TxKind.values},
      columns: ExportColumn.values,
    ),
  ];

  ExportSpec copyWith({String? id, String? name, Set<String>? categories}) =>
      ExportSpec(
        id: id ?? this.id,
        name: name ?? this.name,
        format: format,
        range: range,
        from: from,
        to: to,
        kinds: kinds,
        accounts: accounts,
        categories: categories ?? this.categories,
        columns: columns,
        labels: labels,
        group: group,
        oldestFirst: oldestFirst,
        totals: totals,
        heading: heading,
        logo: logo,
        color: color,
        dates: dates,
        letter: letter,
        landscape: landscape,
      );

  ExportSpec replacingCategory(String old, String other) =>
      !categories.contains(old)
      ? this
      : copyWith(categories: {...categories.where((c) => c != old), other});

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'format': format.name,
    'range': range.name,
    if (from != null) 'from': isoDay(from!),
    if (to != null) 'to': isoDay(to!),
    'kinds': [for (final k in kinds) k.name],
    'accounts': accounts.toList(),
    'categories': categories.toList(),
    'columns': [for (final c in columns) c.name],
    'labels': {for (final e in labels.entries) e.key.name: e.value},
    if (group != null) 'group': group!.name,
    'oldest_first': oldestFirst,
    'totals': totals,
    'heading': heading,
    'logo': logo,
    'color': color,
    'dates': dates,
    'letter': letter,
    'landscape': landscape,
  };

  factory ExportSpec.fromJson(Map<String, Object?> m) {
    DateTime? day(String key) =>
        m[key] == null ? null : parseDay(m[key] as String);
    Set<String> ids(String key) => {...(m[key] as List).cast<String>()};
    return ExportSpec(
      id: m['id'] as String,
      name: m['name'] as String,
      format: ExportFormat.values.byName(m['format'] as String),
      range: ReportRange.values.byName(m['range'] as String),
      from: day('from'),
      to: day('to'),
      kinds: {for (final k in ids('kinds')) TxKind.values.byName(k)},
      accounts: ids('accounts'),
      categories: ids('categories'),
      columns: [for (final c in ids('columns')) ExportColumn.values.byName(c)],
      labels: {
        for (final e in (m['labels'] as Map).entries)
          ExportColumn.values.byName(e.key as String): e.value as String,
      },
      group: m['group'] == null
          ? null
          : ReportGroup.values.byName(m['group'] as String),
      oldestFirst: m['oldest_first'] as bool,
      totals: m['totals'] as bool,
      heading: m['heading'] as String,
      logo: m['logo'] as String,
      color: m['color'] as int,
      dates: m['dates'] as String,
      letter: m['letter'] as bool,
      landscape: m['landscape'] as bool,
    );
  }
}

/// Rows under one heading. The heading is empty when nothing is grouped.
class ExportSection {
  ExportSection(this.title);

  final String title;
  final List<Tx> transactions = [];
}

/// What goes in the file, whatever its format.
class ExportData {
  ExportData(this.store, this.spec, this.period, this.sections);

  final MoneyStore store;
  final ExportSpec spec;
  final Period period;
  final List<ExportSection> sections;

  late final _day = DateFormat(spec.dates);

  int get count => sections.fold(0, (n, s) => n + s.transactions.length);
  Iterable<Tx> get transactions => sections.expand((s) => s.transactions);
  bool get hasMoney => spec.columns.any((c) => c.isMoney);
  bool get showsTotals => spec.totals && hasMoney && count > 0;

  String day(DateTime d) => _day.format(d);

  /// The amount in a money column, with its sign. Null leaves it blank.
  int? money(ExportColumn c, Tx t) => switch (c) {
    ExportColumn.amount => t.kind == TxKind.expense ? -t.amount : t.amount,
    ExportColumn.moneyIn => t.kind == TxKind.income ? t.amount : null,
    ExportColumn.moneyOut => t.kind == TxKind.expense ? t.amount : null,
    _ => null,
  };

  /// Money between the person's own accounts isn't earned or spent.
  int total(ExportColumn c, Iterable<Tx> txs) => txs
      .where((t) => t.kind == TxKind.income || t.kind == TxKind.expense)
      .fold(0, (sum, t) => sum + (money(c, t) ?? 0));

  String text(ExportColumn c, Tx t) => switch (c) {
    ExportColumn.date => day(t.date),
    ExportColumn.kind => t.kind.label,
    ExportColumn.payee => t.payee,
    ExportColumn.category => store.categoryName(t.categoryId),
    ExportColumn.account => store.account(t.accountId)?.name ?? '',
    ExportColumn.toAccount => store.account(t.toAccountId)?.name ?? '',
    ExportColumn.card => store.account(t.cardId)?.name ?? '',
    ExportColumn.note => t.note,
    _ => switch (money(c, t)) {
      final minor? => number(minor),
      null => '',
    },
  };

  String number(int minor) =>
      '${minor < 0 ? '-' : ''}${store.currency.number(minor)}';

  /// The line under the title.
  String get about =>
      '${day(period.start)} to ${day(period.end)}, amounts in ${store.currency.code}';
}

ExportData buildExport(MoneyStore store, ExportSpec spec) {
  final txs = store.transactions;
  final period = ReportSpec(
    id: '',
    name: '',
    range: spec.range,
    from: spec.from,
    to: spec.to,
  ).period(store.today, store.monthStart, txs.lastOrNull?.date);

  final matching = [
    for (final t in txs)
      if (spec.kinds.contains(t.kind) &&
          period.contains(t.date) &&
          (spec.accounts.isEmpty || spec.accounts.any(t.touches)) &&
          (spec.categories.isEmpty ||
              spec.categories.contains(t.categoryId) ||
              spec.categories.contains(store.parents[t.categoryId])))
        t,
  ];

  (String, String) groupOf(Tx t) {
    switch (spec.group) {
      case null:
        return ('', '');
      case ReportGroup.month:
        final month = moneyMonth(t.date, startDay: store.monthStart);
        return (isoDay(month.start), monthLabel(month));
      case ReportGroup.category:
        final id = store.parents[t.categoryId] ?? t.categoryId;
        final name =
            store.category(id)?.name ??
            switch (t.kind) {
              TxKind.transfer => 'Transfers',
              TxKind.loan => t.kind.label,
              _ => 'Balance updates',
            };
        // "Other" exists for both spending and income.
        final key = '$name\u0000${id ?? t.kind.name}';
        return (
          key.toLowerCase(),
          id == Category.otherIncome ? '$name income' : name,
        );
      case ReportGroup.account:
        final name = store.account(t.cardId ?? t.accountId)?.name ?? '';
        return ('$name\u0000${t.cardId ?? t.accountId}'.toLowerCase(), name);
      case ReportGroup.payee:
        final name = t.payee.trim();
        return (name.toLowerCase(), name.isEmpty ? 'No name given' : name);
    }
  }

  final sections = <String, ExportSection>{};
  for (final t in spec.oldestFirst ? matching.reversed : matching) {
    final (key, title) = groupOf(t);
    (sections[key] ??= ExportSection(title)).transactions.add(t);
  }
  final keys = sections.keys.toList();
  // Months already run in the order of the transactions.
  if (spec.group != ReportGroup.month) keys.sort();
  return ExportData(store, spec, period, [for (final k in keys) sections[k]!]);
}
