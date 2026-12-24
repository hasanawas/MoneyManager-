import 'package:material_ui/material_ui.dart';

import '../../data/calc.dart';
import '../../data/report.dart';
import '../../data/report_pdf.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/category_bars.dart';
import '../widgets/common.dart';
import '../widgets/tx_tile.dart';
import 'backup_actions.dart';
import 'exports.dart';
import 'insights.dart';
import 'report_form.dart';
import 'statistics.dart';

/// The person's own reports.
class Reports extends StatelessWidget {
  const Reports({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final flow = flowIn(store.transactions, store.month());
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          Text(
            'Reports',
            style: context.text.headlineSmall?.copyWith(fontSize: 28),
          ),
          const SizedBox(height: 16),
          _Link(
            Icons.pie_chart_outline,
            'Statistics',
            'How much you spend on each category',
            () => open<void>(context, const Statistics()),
          ),
          const SizedBox(height: 12),
          _Link(
            Icons.bar_chart,
            'Month by month',
            '${moneyText(context, flow.income)} in, '
                '${moneyText(context, flow.expense)} out this month',
            () => open<void>(context, const Insights()),
          ),
          const SizedBox(height: 12),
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
