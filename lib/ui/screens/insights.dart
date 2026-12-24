import 'dart:math';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/calc.dart';
import '../theme.dart';
import '../widgets/category_bars.dart';
import '../widgets/common.dart';

/// Money in and out, month by month.
class Insights extends StatefulWidget {
  const Insights({super.key});

  @override
  State<Insights> createState() => _InsightsState();
}

class _InsightsState extends State<Insights> {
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

    return Scaffold(
      appBar: AppBar(title: const Text('Money in and out')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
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
              children: [
                _Line('Money in', flow.income, dot: context.shades.moneyIn),
                const SizedBox(height: 10),
                _Line('Money out', flow.expense, dot: context.shades.moneyOut),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(),
                ),
                _Line(
                  flow.net < 0 ? 'Spent beyond income' : 'Left over',
                  flow.net.abs(),
                ),
                const SizedBox(height: 20),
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
          const SectionTitle('Spending by category'),
          if (spending.isEmpty)
            const EmptyState(
              icon: Icons.pie_chart_outline,
              title: 'Nothing spent',
              body: 'Expenses you add for this month show up here.',
            )
          else
            Panel(child: CategoryBars(spending)),
          const SizedBox(height: 12),
          Text(
            'Transfers between your accounts and credit card payments aren’t counted.',
            style: context.text.bodySmall?.copyWith(
              color: context.shades.quiet,
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.amount, {this.dot});

  final String label;
  final int amount;
  final Color? dot;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (dot != null) ...[
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dot,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
      ],
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Amount(amount, style: context.text.titleMedium),
    ],
  );
}

/// Two bars a month. Tapping a month shows its figures above.
class MonthBars extends StatelessWidget {
  const MonthBars({
    super.key,
    required this.months,
    required this.flows,
    required this.selected,
    required this.onSelected,
  });

  final List<Period> months;
  final List<MoneyFlow> flows;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final top = flows.fold(0, (m, f) => max(m, max(f.income, f.expense)));
    const height = 120.0;

    Widget bar(int value, Color color) => Container(
      width: 12,
      // A sliver still shows that something was there.
      height: top == 0 || value == 0 ? 0 : max(3, height * value / top),
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    );

    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            top == 0 || store.hideAmounts ? '' : store.currency.compact(top),
            style: context.text.bodySmall?.copyWith(
              color: context.shades.quiet,
            ),
          ),
        ),
        Divider(color: context.shades.line),
        Row(
          children: [
            for (final (i, m) in months.indexed)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: i == selected,
                  label:
                      '${monthLabel(m)}, in ${moneyText(context, flows[i].income)}, '
                      'out ${moneyText(context, flows[i].expense)}',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => onSelected(i),
                    child: Column(
                      children: [
                        SizedBox(
                          height: height,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              bar(flows[i].income, context.shades.moneyIn),
                              const SizedBox(width: 2),
                              bar(flows[i].expense, context.shades.moneyOut),
                            ],
                          ),
                        ),
                        Divider(color: context.shades.fieldLine),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: i == selected ? context.shades.tint : null,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            DateFormat('MMM').format(mainMonth(m)),
                            maxLines: 1,
                            textScaler: MediaQuery.textScalerOf(context)
                                .clamp(maxScaleFactor: 1.1),
                            style: context.text.bodySmall?.copyWith(
                              fontWeight: i == selected
                                  ? FontWeight.w700
                                  : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
