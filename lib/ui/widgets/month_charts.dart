import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/insights.dart';
import '../theme.dart';
import 'charts.dart';
import 'common.dart';

/// Spending so far this month as a line, against the month before.
class SpendingPace extends StatefulWidget {
  const SpendingPace({super.key, this.back = 0});

  /// Months before the current one.
  final int back;

  @override
  State<SpendingPace> createState() => _SpendingPaceState();
}

class _SpendingPaceState extends State<SpendingPace> {
  int? _day;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final month = store.month(widget.back);
    final before = store.month(widget.back + 1);
    final now = runningSpending(
      store.transactions,
      month,
      until: widget.back == 0 ? store.today : null,
    );
    final past = runningSpending(store.transactions, before);
    final last = now.length - 1;
    final day = _day ?? last;
    int upTo(List<int> days) => days[day.clamp(0, days.length - 1)];
    final difference = upTo(now) - upTo(past);
    final date = addDays(month.start, day);

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            day > last
                ? 'Last month by day ${day + 1}'
                : day == last && widget.back == 0
                ? 'Spent so far'
                : 'Spent by ${shortDay(date)}',
            style: TextStyle(color: context.shades.quiet),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Amount(
              day > last ? upTo(past) : upTo(now),
              style: context.text.headlineSmall,
            ),
          ),
          if (past.last > 0 && day <= last)
            Text(
              difference == 0
                  ? 'Same as the month before'
                  : '${moneyText(context, difference.abs())} '
                        '${difference < 0 ? 'less' : 'more'} than the month before '
                        'by then',
              style: TextStyle(
                color: difference > 0
                    ? context.shades.warn
                    : context.shades.positive,
              ),
            ),
          const SizedBox(height: 12),
          LineChart(
            [
              LineSeries(past, context.shades.fieldLine),
              LineSeries(now, context.shades.moneyOut, filled: true),
            ],
            onTouch: (i) => setState(() => _day = i),
            label: 'Spending day by day, this month and the month before',
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              ChartKey(context.shades.moneyOut, monthLabel(month)),
              ChartKey(context.shades.fieldLine, monthLabel(before)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A calendar whose days are darker the more was spent on them.
class SpendingCalendar extends StatefulWidget {
  const SpendingCalendar(this.month, {super.key});

  final Period month;

  @override
  State<SpendingCalendar> createState() => _SpendingCalendarState();
}

class _SpendingCalendarState extends State<SpendingCalendar> {
  DateTime? _day;

  @override
  void didUpdateWidget(SpendingCalendar old) {
    super.didUpdateWidget(old);
    if (old.month.start != widget.month.start) _day = null;
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final spent = spendingByDay(store.transactions, widget.month);
    // Ranked, so that one large bill doesn't make every other day look empty.
    final amounts = spent.values.toSet().toList()..sort();
    double strength(int amount) =>
        .2 + .8 * (amounts.indexOf(amount) + 1) / amounts.length;
    final start = widget.month.start;
    final first = addDays(start, 1 - start.weekday);
    final weeks = (daysBetween(first, widget.month.end) + 7) ~/ 7;
    final quiet = context.text.bodySmall?.copyWith(color: context.shades.quiet);
    final free = [
      for (
        var d = start;
        !d.isAfter(widget.month.end) && !d.isAfter(store.today);
        d = addDays(d, 1)
      )
        if (!spent.containsKey(d)) d,
    ].length;

    Widget cell(DateTime d) {
      if (!widget.month.contains(d)) return const SizedBox(height: 40);
      final amount = spent[d] ?? 0;
      final fill = amount == 0
          ? context.shades.line.withValues(alpha: .5)
          : Color.lerp(
              context.shades.card,
              context.shades.moneyOut,
              strength(amount),
            )!;
      final future = d.isAfter(store.today);
      return Semantics(
        button: true,
        label: '${shortDay(d)}, ${moneyText(context, amount)}',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: future ? null : () => setState(() => _day = d),
          child: Container(
            height: 40,
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: future ? null : fill,
              borderRadius: BorderRadius.circular(8),
              border: d == _day
                  ? Border.all(color: context.shades.ink, width: 2)
                  : null,
            ),
            child: Text(
              '${d.day}',
              textScaler: TextScaler.noScaling,
              style: context.text.bodySmall?.copyWith(
                color: future || amount == 0
                    ? context.shades.quiet
                    : fill.computeLuminance() > .3
                    ? Brand.midnight
                    : Colors.white,
              ),
            ),
          ),
        ),
      );
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _day == null
                ? free == 1
                      ? '1 day with nothing spent. Tap a day to see it.'
                      : '$free days with nothing spent. Tap a day to see it.'
                : '${longDay(_day!)}: ${moneyText(context, spent[_day] ?? 0)}',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Text(d, textAlign: TextAlign.center, style: quiet),
                ),
            ],
          ),
          for (var w = 0; w < weeks; w++)
            Row(
              children: [
                for (var d = 0; d < 7; d++)
                  Expanded(child: cell(addDays(first, 7 * w + d))),
              ],
            ),
        ],
      ),
    );
  }
}

/// Short facts about this month, each with a mark that says if it's good news.
class InsightList extends StatelessWidget {
  const InsightList({super.key, this.limit});

  final int? limit;

  @override
  Widget build(BuildContext context) {
    final all = insightsOf(
      Money.of(context),
      (minor) => moneyText(context, minor),
    );
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, x) in all.take(limit ?? all.length).indexed) ...[
            if (i > 0) const Divider(indent: 70),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: IconBubble(
                switch (x.mood) {
                  Mood.good => Icons.thumb_up_outlined,
                  Mood.watch => Icons.trending_up,
                  Mood.plain => Icons.lightbulb_outline,
                },
                color: switch (x.mood) {
                  Mood.good => context.shades.positive,
                  Mood.watch => context.shades.warn,
                  Mood.plain => null,
                },
              ),
              title: Text(x.title),
              subtitle: Text(
                x.body,
                style: TextStyle(color: context.shades.quiet),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
