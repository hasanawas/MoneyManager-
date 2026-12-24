import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/calc.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/tx_tile.dart';

/// Everything that happened, a month to a page. A search looks in all months.
class Activity extends StatefulWidget {
  const Activity({super.key});

  @override
  State<Activity> createState() => _ActivityState();
}

class _ActivityState extends State<Activity> {
  final _search = TextEditingController();
  final _pages = PageController();

  /// Empty means everything.
  final _kinds = <TxKind>{};
  Account? _account;

  /// Months before the current one.
  int _back = 0;

  @override
  void dispose() {
    _search.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _turn(int to) => _pages.animateToPage(
    to,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  bool _here(Tx t) => _account == null || t.touches(_account!.id);
  bool _shown(Tx t) => _here(t) && (_kinds.isEmpty || _kinds.contains(t.kind));

  /// How many months there are to turn through.
  int _months(MoneyStore store) {
    final oldest = store.transactions.lastOrNull?.date ?? store.today;
    var n = 1;
    while (store.month(n - 1).start.isAfter(oldest)) {
      n++;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final query = _search.text.trim().toLowerCase();
    final months = _months(store);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              'Activity',
              style: context.text.headlineSmall?.copyWith(fontSize: 28),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search all months',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Everything'),
                  showCheckmark: false,
                  selected: _kinds.isEmpty,
                  onSelected: (_) => setState(_kinds.clear),
                ),
                for (final (k, label) in const [
                  (TxKind.expense, 'Expenses'),
                  (TxKind.income, 'Income'),
                  (TxKind.transfer, 'Transfers'),
                  (TxKind.loan, 'Lent and borrowed'),
                  (TxKind.adjustment, 'Balance updates'),
                ])
                  FilterChip(
                    label: Text(label),
                    showCheckmark: false,
                    selected: _kinds.contains(k),
                    onSelected: (on) =>
                        setState(() => on ? _kinds.add(k) : _kinds.remove(k)),
                  ),
                FilterChip(
                  label: Text(_account?.name ?? 'Any account'),
                  showCheckmark: false,
                  selected: _account != null,
                  onSelected: (_) async {
                    if (_account != null) {
                      return setState(() => _account = null);
                    }
                    final a = await pickAccount(
                      context,
                      title: 'Show one account',
                      where: (_) => true,
                    );
                    if (a != null && mounted) setState(() => _account = a);
                  },
                ),
              ],
            ),
          ),
          if (query.isNotEmpty)
            Expanded(child: _results(store, query))
          else ...[
            Row(
              children: [
                IconButton(
                  tooltip: 'Earlier month',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _back + 1 >= months
                      ? null
                      : () => _turn(_back + 1),
                ),
                Expanded(
                  child: Text(
                    monthLabel(store.month(_back)),
                    textAlign: TextAlign.center,
                    style: context.text.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Later month',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: _back == 0 ? null : () => _turn(_back - 1),
                ),
              ],
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                // The past lies to the left.
                reverse: true,
                itemCount: months,
                onPageChanged: (i) => setState(() => _back = i),
                itemBuilder: (context, i) => _month(store, store.month(i)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _month(MoneyStore store, Period month) {
    final here = store.transactions
        .where((t) => month.contains(t.date) && _here(t))
        .toList();
    return _days(
      store,
      here.where(_shown),
      top: _MonthTotals(flowIn(here, month)),
      empty: EmptyState(
        icon: Icons.receipt_long_outlined,
        title: here.isEmpty ? 'Nothing this month' : 'None of these',
        body: here.isEmpty
            ? 'Swipe to see other months.'
            : 'Tap Everything to see the rest of this month.',
      ),
    );
  }

  Widget _results(MoneyStore store, String query) {
    final amount = store.currency.parse(query);
    return _days(
      store,
      store.transactions.where(
        (t) =>
            _shown(t) &&
            (t.payee.toLowerCase().contains(query) ||
                t.note.toLowerCase().contains(query) ||
                store
                    .categoryName(t.categoryId)
                    .toLowerCase()
                    .contains(query) ||
                (amount != null && t.amount.abs() == amount)),
      ),
      empty: const EmptyState(
        icon: Icons.search_off,
        title: 'No matches',
        body: 'Try another word, or clear a filter.',
      ),
    );
  }

  Widget _days(
    MoneyStore store,
    Iterable<Tx> txs, {
    Widget? top,
    required Widget empty,
  }) {
    final days = <DateTime, List<Tx>>{};
    for (final t in txs) {
      (days[t.date] ??= []).add(t);
    }
    final entries = days.entries.toList();
    final lead = [?top, if (entries.isEmpty) empty];
    final quiet = context.text.titleSmall?.copyWith(
      color: context.shades.quiet,
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
      itemCount: lead.length + entries.length,
      itemBuilder: (context, i) {
        if (i < lead.length) return lead[i];
        final MapEntry(key: day, value: list) = entries[i - lead.length];
        final spent = flowIn(list, Period(day, day)).expense;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(friendlyDay(day, store.today), style: quiet),
                  ),
                  // One expense already shows its own amount.
                  if (spent > 0 && list.length > 1)
                    Text('Spent ${moneyText(context, spent)}', style: quiet),
                ],
              ),
            ),
            TxPanel(list),
          ],
        );
      },
    );
  }
}

/// What came in, what went out, and what that leaves.
class _MonthTotals extends StatelessWidget {
  const _MonthTotals(this.flow);

  final MoneyFlow flow;

  @override
  Widget build(BuildContext context) {
    Widget side(String label, int amount, Color dot) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: dot,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(color: context.shades.quiet),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Amount(amount, style: context.text.titleLarge),
          ),
        ],
      ),
    );

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              side('Earned', flow.income, context.shades.moneyIn),
              const SizedBox(width: 12),
              side('Spent', flow.expense, context.shades.moneyOut),
            ],
          ),
          if (flow.income > 0) ...[
            const SizedBox(height: 14),
            Meter(
              flow.expense / flow.income,
              color: context.shades.moneyOut,
              track: context.shades.moneyIn,
            ),
          ],
          const SizedBox(height: 10),
          Text(
            flow.net < 0
                ? '${moneyText(context, -flow.net)} more spent than earned'
                : '${moneyText(context, flow.net)} left over',
            style: context.text.titleSmall,
          ),
        ],
      ),
    );
  }
}
