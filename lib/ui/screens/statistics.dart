import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/report.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/category_bars.dart';
import '../widgets/common.dart';
import '../widgets/tx_tile.dart';

enum _Span {
  month('Month'),
  year('Year'),
  all('All time');

  const _Span(this.label);
  final String label;
}

Report _run(
  MoneyStore store,
  Period? period, {
  required bool income,
  String? category,
  bool split = false,
}) => runReport(
  ReportSpec(
    id: '',
    name: '',
    income: income,
    range: period == null ? ReportRange.allTime : ReportRange.custom,
    from: period?.start,
    to: period?.end,
    categories: {?category},
  ),
  store.transactions,
  today: store.today,
  monthStart: store.monthStart,
  parents: store.parents,
  splitCategories: split,
);

String _count(int n) => n == 1 ? '1 transaction' : '$n transactions';

/// How much went to each category, for a month, a year or all time.
class Statistics extends StatefulWidget {
  const Statistics({super.key});

  @override
  State<Statistics> createState() => _StatisticsState();
}

class _StatisticsState extends State<Statistics> {
  _Span _span = _Span.month;
  bool _income = false;

  /// Months or years before the current one.
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final year = store.today.year - _back;
    final period = switch (_span) {
      _Span.month => store.month(_back),
      _Span.year => Period(DateTime(year), DateTime(year, 12, 31)),
      _Span.all => null,
    };
    final title = switch (_span) {
      _Span.month => monthLabel(period!),
      _Span.year => '$year',
      _Span.all => 'All time',
    };
    final report = _run(store, period, income: _income);
    final used = {for (final r in report.rows) r.key};
    final unused = [
      for (final c in store.categories)
        if (c.income == _income && c.parentId == null && !used.contains(c.id))
          c.name,
    ];
    final quiet = TextStyle(color: context.shades.quiet);

    return Scaffold(
      appBar: AppBar(title: const Text('Statistics')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Expenses')),
              ButtonSegment(value: true, label: Text('Income')),
            ],
            selected: {_income},
            onSelectionChanged: (s) => setState(() => _income = s.first),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final s in _Span.values)
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(s.label),
                  selected: s == _span,
                  onSelected: (_) => setState(() {
                    _span = s;
                    _back = 0;
                  }),
                ),
            ],
          ),
          if (_span != _Span.all)
            Row(
              children: [
                IconButton(
                  tooltip: 'Earlier',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => setState(() => _back++),
                ),
                Expanded(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Later',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _back == 0 ? null : () => setState(() => _back--),
                ),
              ],
            ),
          const SizedBox(height: 8),
          if (report.rows.isEmpty)
            EmptyState(
              icon: Icons.pie_chart_outline,
              title: _income ? 'No income' : 'Nothing spent',
              body: 'What you add for this time shows up here, by category.',
            )
          else
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_income ? 'Total income' : 'Total spent', style: quiet),
                  FittedBox(
                    child: Amount(
                      report.total,
                      style: context.text.displaySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  RankedBars(color: _income ? context.shades.moneyIn : null, [
                    for (final r in report.rows)
                      BarRow(
                        store.category(r.key)?.name ?? 'Other',
                        r.amount,
                        icon: categoryIcon(store.category(r.key)),
                        iconColor: categoryColor(
                          context,
                          store.category(r.key),
                        ),
                        note: _count(r.count),
                        onTap: () => open<void>(
                          context,
                          CategoryStatistics(
                            r.key,
                            income: _income,
                            period: period,
                            title: title,
                          ),
                        ),
                      ),
                  ]),
                ],
              ),
            ),
          if (report.rows.isNotEmpty && unused.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${_income ? 'No income from' : 'Nothing spent on'} '
                '${unused.join(', ')}.',
                style: quiet,
              ),
            ),
        ],
      ),
    );
  }
}

/// One category: its total, its last six months and its transactions.
class CategoryStatistics extends StatelessWidget {
  const CategoryStatistics(
    this.id, {
    super.key,
    required this.income,
    required this.period,
    required this.title,
  });

  final String id;
  final bool income;

  /// Null for all time.
  final Period? period;
  final String title;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final Category? category = store.category(id);
    final report = _run(
      store,
      period,
      income: income,
      category: id,
      split: true,
    );
    final parts = report.rows.any((r) => r.key != id) ? report.rows : const [];
    final months = [
      for (var back = 0; back < 6; back++)
        (
          monthLabel(store.month(back)),
          _run(store, store.month(back), income: income, category: id).total,
        ),
    ];
    final quiet = TextStyle(color: context.shades.quiet);
    final color = income ? context.shades.moneyIn : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(category == null ? 'Other' : store.categoryName(id)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: quiet),
                FittedBox(
                  child: Amount(report.total, style: context.text.displaySmall),
                ),
                Text(_count(report.transactions.length), style: quiet),
              ],
            ),
          ),
          if (parts.isNotEmpty) ...[
            const SectionTitle('Subcategories'),
            Panel(
              child: RankedBars(color: color, [
                for (final r in parts)
                  BarRow(
                    r.key == id
                        ? 'No subcategory'
                        : store.category(r.key)?.name ?? 'Other',
                    r.amount,
                    icon: categoryIcon(store.category(r.key)),
                    iconColor: categoryColor(context, store.category(r.key)),
                    note: _count(r.count),
                    onTap: r.key == id
                        ? null
                        : () => open<void>(
                            context,
                            CategoryStatistics(
                              r.key,
                              income: income,
                              period: period,
                              title: title,
                            ),
                          ),
                  ),
              ]),
            ),
          ],
          const SectionTitle('Last six months'),
          Panel(
            child: RankedBars(shares: false, color: color, [
              for (final (label, amount) in months) BarRow(label, amount),
            ]),
          ),
          if (report.transactions.isNotEmpty) ...[
            const SectionTitle('Transactions'),
            TxPanel(report.transactions.take(100).toList(), showDate: true),
            if (report.transactions.length > 100)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Showing the latest 100 of ${report.transactions.length}.',
                  style: quiet,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
