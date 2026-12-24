import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/calc.dart';
import '../../data/insights.dart';
import '../../data/report.dart';
import '../../data/report_pdf.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/category_bars.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/month_charts.dart';
import '../widgets/tx_tile.dart';
import 'backup_actions.dart';
import 'exports.dart';
import 'insights.dart';
import 'report_form.dart';
import 'statistics.dart';

/// This month in charts, then the person's own reports.
class Reports extends StatefulWidget {
  const Reports({super.key});

  @override
  State<Reports> createState() => _ReportsState();
}

class _ReportsState extends State<Reports> {
  /// Months before the current one.
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final month = store.month(_back);
    final flow = flowIn(store.transactions, month);
    final spending = spendingByCategory(
      store.transactions,
      month,
      parents: store.parents,
    );
    // Six months at a time, moving along once the chosen one falls outside.
    final page = _back ~/ 6 * 6;
    final months = [for (var i = page + 5; i >= page; i--) store.month(i)];
    final quiet = TextStyle(color: context.shades.quiet);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          Text(
            'Reports',
            style: context.text.headlineSmall?.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                tooltip: 'Earlier month',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _back++),
              ),
              Expanded(
                child: Text(
                  monthLabel(month),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Later month',
                icon: const Icon(Icons.chevron_right),
                onPressed: _back == 0 ? null : () => setState(() => _back--),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  flow.net < 0 ? 'Spent beyond income' : 'Left over',
                  style: quiet,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount(
                    flow.net.abs(),
                    style: context.text.displaySmall,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    ChartKey(
                      context.shades.moneyIn,
                      'In ${moneyText(context, flow.income)}',
                    ),
                    ChartKey(
                      context.shades.moneyOut,
                      'Out ${moneyText(context, flow.expense)}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                MonthBars(
                  months: months,
                  flows: [
                    for (final m in months) flowIn(store.transactions, m),
                  ],
                  selected: 5 - _back % 6,
                  onSelected: (i) => setState(() => _back = page + 5 - i),
                ),
              ],
            ),
          ),
          if (_back == 0 && insightsOf(store, (_) => '').isNotEmpty) ...[
            const SectionTitle('Good to know'),
            const InsightList(),
          ],
          if (spending.isNotEmpty) ...[
            SectionTitle(
              'Where it went',
              action: 'Statistics',
              onAction: () => open<void>(context, const Statistics()),
            ),
            Panel(
              child: SpendingRing(
                spending,
                onTap: (id) => open<void>(
                  context,
                  CategoryStatistics(
                    id,
                    income: false,
                    period: month,
                    title: monthLabel(month),
                  ),
                ),
              ),
            ),
            const SectionTitle('Day by day'),
            SpendingPace(back: _back),
            const SizedBox(height: 12),
            SpendingCalendar(month),
          ],
          const SizedBox(height: 24),
          _Link(
            Icons.ios_share,
            'Export files',
            'PDF, Excel, Word or CSV, laid out your way',
            () => open<void>(context, const Exports()),
          ),
          const SectionTitle('Your reports'),
          if (store.reports.isEmpty)
            const Panel(
              child: EmptyState(
                icon: Icons.insert_chart_outlined,
                title: 'Build your own',
                body: 'Choose the dates, accounts and categories that matter to you.',
              ),
            )
          else
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, r) in store.reports.indexed) ...[
                    if (i > 0) const Divider(indent: 16),
                    ListTile(
                      title: Text(r.name),
                      subtitle: Text(
                        '${r.range == ReportRange.custom ? 'Chosen dates' : r.range.label}'
                        ', by ${r.group.label.toLowerCase()}',
                        style: TextStyle(color: context.shades.quiet),
                      ),
                      trailing: Amount(
                        reportOf(store, r).total,
                        style: context.text.titleSmall,
                      ),
                      onTap: () => open<void>(context, ReportView(r.id)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.icon, this.title, this.about, this.onTap);

  final IconData icon;
  final String title, about;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    child: Row(
      children: [
        IconBubble(icon),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.text.titleMedium),
              Text(about, style: TextStyle(color: context.shades.quiet)),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}

Report reportOf(MoneyStore store, ReportSpec spec) => runReport(
  spec,
  store.transactions,
  today: store.today,
  monthStart: store.monthStart,
  parents: store.parents,
);

class ReportView extends StatelessWidget {
  const ReportView(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final spec = store.reports.where((r) => r.id == id).firstOrNull;
    if (spec == null) return const Scaffold();
    final report = reportOf(store, spec);
    final filters = reportFilters(store, spec);
    final quiet = TextStyle(color: context.shades.quiet);

    return Scaffold(
      appBar: AppBar(
        title: Text(spec.name),
        actions: [
          IconButton(
            tooltip: 'Change this report',
            icon: const Icon(Icons.tune),
            onPressed: () => open<void>(context, ReportForm(existing: spec)),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'More',
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              if (report.rows.isNotEmpty) ...[
                PopupMenuItem(
                  value: () => shareReport(
                    context,
                    '${fileName(spec.name)}.pdf',
                    () => reportPdf(store, spec, report),
                    'application/pdf',
                  ),
                  child: const Text('Share as PDF'),
                ),
                PopupMenuItem(
                  value: () => shareReport(
                    context,
                    '${fileName(spec.name)}.csv',
                    () async => csvBytes(store.toCsv(report.transactions)),
                    'text/csv',
                  ),
                  child: const Text('Share as spreadsheet'),
                ),
              ],
              PopupMenuItem(
                value: () {
                  Navigator.pop(context);
                  store.deleteReport(id);
                  notify(
                    context,
                    'Report deleted',
                    undo: () => store.saveReport(spec),
                  );
                },
                child: const Text('Delete report'),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text('${report.period}', style: quiet),
          if (filters.isNotEmpty) Text(filters, style: quiet),
          const SizedBox(height: 16),
          if (report.rows.isEmpty)
            EmptyState(
              icon: Icons.search_off,
              title: 'Nothing to report',
              body:
                  'No ${spec.income ? 'income' : 'spending'} matches these choices.',
              action: 'Change this report',
              onAction: () => open<void>(context, ReportForm(existing: spec)),
            )
          else ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    spec.income ? 'Total income' : 'Total spent',
                    style: quiet,
                  ),
                  FittedBox(
                    child: Amount(
                      report.total,
                      style: context.text.displaySmall,
                    ),
                  ),
                  const SizedBox(height: 12),
                  RankedBars(
                    color: spec.income ? context.shades.moneyIn : null,
                    [
                      for (final r in report.rows)
                        BarRow(
                          reportRowName(store, spec.group, r.key),
                          r.amount,
                          icon: switch (spec.group) {
                            ReportGroup.category => categoryIcon(
                              store.category(r.key),
                            ),
                            ReportGroup.account => switch (store.account(
                              r.key,
                            )) {
                              final a? => accountIcon(a.type),
                              null => null,
                            },
                            _ => null,
                          },
                          note: r.count == 1
                              ? '1 transaction'
                              : '${r.count} transactions',
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (spec.group != ReportGroup.month && report.period.days > 1)
              _OverTime(report, income: spec.income),
            const SectionTitle('Transactions'),
            TxPanel(report.transactions.take(100).toList(), showDate: true),
            if (report.transactions.length > 100)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'Showing the latest 100 of ${report.transactions.length}. '
                  'A shared report has them all.',
                  style: quiet,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// A report's amounts by day, or by month when it covers a long time, and what
/// stands out in them.
class _OverTime extends StatefulWidget {
  const _OverTime(this.report, {required this.income});

  final Report report;
  final bool income;

  @override
  State<_OverTime> createState() => _OverTimeState();
}

class _OverTimeState extends State<_OverTime> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final period = widget.report.period;
    // Days still to come would lower the average.
    final end = period.end.isAfter(store.today) ? store.today : period.end;
    final byDay = period.days <= 62;
    Period month(DateTime d) => moneyMonth(d, startDay: store.monthStart);
    final spans = <Period>[
      if (byDay)
        for (var d = period.start; !d.isAfter(end); d = addDays(d, 1))
          Period(d, d)
      else
        for (
          var m = month(period.start);
          !m.start.isAfter(end);
          m = month(addDays(m.end, 1))
        )
          m,
    ];
    if (spans.length < 2) return const SizedBox.shrink();
    final totals = List.filled(spans.length, 0);
    for (final t in widget.report.transactions) {
      final i = byDay
          ? daysBetween(period.start, t.date)
          : spans.indexWhere((s) => s.contains(t.date));
      if (i >= 0 && i < totals.length) totals[i] += t.amount;
    }
    final total = widget.report.total;
    final largest = widget.report.transactions.reduce(
      (a, b) => b.amount > a.amount ? b : a,
    );
    String name(int i) =>
        byDay ? shortDay(spans[i].start) : monthLabel(spans[i]);
    final chosen = (_selected ?? spans.length) < spans.length
        ? _selected
        : null;
    final quiet = TextStyle(color: context.shades.quiet);

    Widget fact(String label, String value) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: quiet)),
          const SizedBox(width: 12),
          Flexible(child: Text(value, textAlign: TextAlign.right)),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(byDay ? 'Day by day' : 'Month by month'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                chosen == null
                    ? 'Tap a column to see it'
                    : '${name(chosen)}: ${moneyText(context, totals[chosen])}',
                style: chosen == null ? quiet : null,
              ),
              const SizedBox(height: 12),
              ColumnChart(
                totals,
                selected: chosen,
                onSelected: (i) => setState(() => _selected = i),
                label: (i) => '${name(i)}, ${moneyText(context, totals[i])}',
                color: widget.income ? context.shades.moneyIn : null,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(child: Text(name(0), style: quiet)),
                  Text(name(spans.length - 1), style: quiet),
                ],
              ),
              const SizedBox(height: 6),
              fact(
                byDay ? 'Average a day' : 'Average a month',
                moneyText(context, (total / spans.length).round()),
              ),
              fact(
                'Largest',
                [
                  moneyText(context, largest.amount),
                  if (largest.payee.isNotEmpty) largest.payee,
                  shortDay(largest.date),
                ].join(', '),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
