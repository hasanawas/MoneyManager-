import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/calc.dart';
import '../../data/insights.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import '../widgets/month_charts.dart';
import '../widgets/tx_tile.dart';
import 'account_detail.dart';
import 'account_form.dart';
import 'customize_home.dart';
import 'goals.dart';
import 'insights.dart';
import 'loans.dart';
import 'plan.dart' show BudgetPanel;
import 'profile.dart';
import 'reports.dart';
import 'settings.dart';
import 'statistics.dart';

class Overview extends StatelessWidget {
  const Overview({super.key, required this.onSeeActivity});

  final VoidCallback onSeeActivity;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: lightStatusBar,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 104),
        children: [
          _Header(store),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (store.activeAccounts.isEmpty)
                  EmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Start with one account',
                    body: 'Add a bank account, card or your cash to see your total.',
                    action: 'Add an account',
                    onAction: () => open<void>(context, const AccountForm()),
                  )
                else ...[
                  for (final section in HomeSection.shown(store))
                    ..._section(context, store, section),
                  if (store.transactions.isEmpty)
                    const EmptyState(
                      icon: Icons.receipt_long_outlined,
                      title: 'No transactions yet',
                      body:
                          'Tap Add when you next spend, receive or move money.',
                    ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    icon: const Icon(Icons.dashboard_customize_outlined),
                    label: const Text('Customize this screen'),
                    onPressed: () => open<void>(context, const CustomizeHome()),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    MoneyStore store,
    HomeSection section,
  ) {
    Widget rows(List<Widget> tiles) => Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, t) in tiles.indexed) ...[
            if (i > 0) const Divider(indent: 70),
            t,
          ],
        ],
      ),
    );

    switch (section) {
      case HomeSection.month:
        final flow = flowIn(store.transactions, store.month());
        return [
          SectionTitle(
            section.label,
            action: 'Details',
            onAction: () => open<void>(context, const Insights()),
          ),
          Row(
            children: [
              Expanded(child: _FlowTile('Money in', flow.income, true)),
              const SizedBox(width: 12),
              Expanded(child: _FlowTile('Money out', flow.expense, false)),
            ],
          ),
        ];
      case HomeSection.pace:
        return [
          if (flowIn(
                store.transactions,
                Period(store.month(1).start, store.today),
              ).expense >
              0) ...[
            SectionTitle(section.label),
            const SpendingPace(),
          ],
        ];
      case HomeSection.insights:
        return [
          if (insightsOf(store, (_) => '').isNotEmpty) ...[
            SectionTitle(section.label),
            const InsightList(limit: 3),
          ],
        ];
      case HomeSection.upcoming:
        final upcoming = _upcoming(store);
        return [
          if (upcoming.isNotEmpty) ...[
            SectionTitle(section.label),
            rows(upcoming),
          ],
        ];
      case HomeSection.spending:
        final spending = spendingByCategory(
          store.transactions,
          store.month(),
          parents: store.parents,
        );
        return [
          if (spending.isNotEmpty) ...[
            SectionTitle(
              section.label,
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
                    period: store.month(),
                    title: monthLabel(store.month()),
                  ),
                ),
              ),
            ),
          ],
        ];
      case HomeSection.latest:
        return [
          if (store.transactions.isNotEmpty) ...[
            SectionTitle(
              section.label,
              action: 'See all',
              onAction: onSeeActivity,
            ),
            TxPanel(store.transactions.take(5).toList(), showDate: true),
          ],
        ];
      case HomeSection.accounts:
        return [
          SectionTitle(section.label),
          rows([
            for (final a in store.moneyAccounts)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                leading: IconBubble(accountIcon(a.type)),
                title: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Amount(
                  store.balance(a),
                  style: context.text.titleSmall,
                ),
                onTap: () => open<void>(context, AccountDetail(a.id)),
              ),
          ]),
        ];
      case HomeSection.budgets:
        final budgeted = store.categories.where(
          (c) => store.budgets.containsKey(c.id),
        );
        return [
          if (budgeted.isNotEmpty) SectionTitle(section.label),
          for (final c in budgeted) ...[
            BudgetPanel(c, store.spentOn(c.id), store.budgets[c.id]!),
            const SizedBox(height: 12),
          ],
        ];
      case HomeSection.goals:
        return [
          if (store.goals.isNotEmpty) SectionTitle(section.label),
          for (final g in store.goals) ...[
            GoalPanel(g),
            const SizedBox(height: 12),
          ],
        ];
      case HomeSection.loans:
        return [
          if (store.loans.any(store.isOpen)) ...[
            SectionTitle(section.label),
            const LoanSummary(),
          ],
        ];
      case HomeSection.reports:
        return [
          if (store.reports.isNotEmpty) ...[
            SectionTitle(section.label),
            rows([
              for (final r in store.reports)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  leading: const IconBubble(Icons.insert_chart_outlined),
                  title: Text(r.name),
                  trailing: Amount(
                    reportOf(store, r).total,
                    style: context.text.titleSmall,
                  ),
                  onTap: () => open<void>(context, ReportView(r.id)),
                ),
            ]),
          ],
        ];
    }
  }

  /// Card payments still due, then what repeats in the next two weeks.
  List<Widget> _upcoming(MoneyStore store) {
    final items = <(DateTime, Widget)>[
      for (final card in store.creditCards)
        if (store.statusOf(card) case CardStatus(:final dueDate?, :final due)
            when due > 0)
          (dueDate, _CardDue(card, dueDate, due)),
      for (final l in store.loans)
        if (l.due case final due?
            when store.isOpen(l) && daysBetween(store.today, due) <= 14)
          (due, LoanTile(l)),
      for (final r in store.recurring)
        if (!r.paused && daysBetween(store.today, r.next) <= 14)
          (r.next, _RepeatDue(r)),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final i in items.take(5)) i.$2];
  }
}

String dueText(DateTime due, DateTime today) => switch (daysBetween(
  today,
  due,
)) {
  < 0 && final n => n == -1 ? 'Was due yesterday' : 'Was due ${-n} days ago',
  0 => 'Due today',
  1 => 'Due tomorrow',
  < 7 && final n => 'Due in $n days',
  _ => 'Due ${shortDay(due)}',
};

class _CardDue extends StatelessWidget {
  const _CardDue(this.card, this.date, this.due);

  final Account card;
  final DateTime date;
  final int due;

  @override
  Widget build(BuildContext context) {
    final today = Money.of(context).today;
    final days = daysBetween(today, date);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(days < 0 ? Icons.error_outline : Icons.credit_card),
      title: Text(card.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        dueText(date, today),
        style: TextStyle(
          color: days < 0
              ? context.shades.alert
              : days <= 3
              ? context.shades.warn
              : context.shades.quiet,
        ),
      ),
      trailing: Amount(due, style: context.text.titleSmall),
      onTap: () => open<void>(context, AccountDetail(card.id)),
    );
  }
}

class _RepeatDue extends StatelessWidget {
  const _RepeatDue(this.r);

  final Recurring r;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final t = r.template;
    final category = store.category(t.categoryId);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(
        t.kind == TxKind.transfer ? Icons.swap_horiz : categoryIcon(category),
        color: categoryColor(context, category),
      ),
      title: Text(
        t.payee.isNotEmpty ? t.payee : category?.name ?? 'Transfer',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${friendlyDay(r.next, store.today)}, added for you',
        style: TextStyle(color: context.shades.quiet),
      ),
      trailing: Amount(
        t.kind == TxKind.expense ? -t.amount : t.amount,
        plus: t.kind == TxKind.income,
        style: context.text.titleSmall,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.store);

  final MoneyStore store;

  @override
  Widget build(BuildContext context) {
    final have = store.totalHave, owe = store.totalOwe;
    const soft = Color(0xFFC3CFE0);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: context.shades.accent.horizon,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.paddingOf(context).top + 8,
        8,
        24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'Your profile',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => open<void>(context, const Profile()),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          if (store.photo == null && store.ownerName.isEmpty)
                            const WalletSymbol(size: 28)
                          else
                            Avatar(store, size: 40),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              store.ownerName.isEmpty
                                  ? 'Wallet Wise'
                                  : store.ownerName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.titleMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                color: Colors.white,
                tooltip: store.hideAmounts ? 'Show amounts' : 'Hide amounts',
                icon: Icon(
                  store.hideAmounts
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () =>
                    store.setSetting('hide', store.hideAmounts ? '0' : '1'),
              ),
              IconButton(
                color: Colors.white,
                tooltip: dark ? 'Light mode' : 'Dark mode',
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
                onPressed: () =>
                    store.setSetting('theme', dark ? 'light' : 'dark'),
              ),
              IconButton(
                color: Colors.white,
                tooltip: 'Settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => open<void>(context, const Settings()),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  owe > 0 ? 'What’s yours after debts' : 'Your total',
                  style: context.text.bodyMedium?.copyWith(color: soft),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount(
                    store.netPosition,
                    style: context.text.displaySmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
                if (!store.hideAmounts) const _Trend(),
                if (have + owe > 0 && !store.hideAmounts) ...[
                  const SizedBox(height: 20),
                  _Split(have: have, owe: owe),
                ],
                if (have + owe > 0) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _Side('You have', have, context.shades.accent.soft),
                      const SizedBox(width: 12),
                      if (owe > 0) _Side('You owe', owe, _Split.oweColor),
                    ],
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

/// How the total moved over the last three months.
class _Trend extends StatefulWidget {
  const _Trend();

  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  int? _touched;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final oldest = store.transactions.lastOrNull?.date ?? store.today;
    final from = addDays(store.today, -90);
    final days = positionHistory(store, oldest.isAfter(from) ? oldest : from);
    // Too short a line says nothing.
    if (days.length < 8) return const SizedBox.shrink();
    final (day, amount) = days[_touched ?? days.length - 1];
    final change = store.netPosition - days.first.$2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _touched != null
              ? '${shortDay(day)}: ${moneyText(context, amount)}'
              : change == 0
              ? 'Same as on ${shortDay(days.first.$1)}'
              : '${change > 0 ? 'Up' : 'Down'} ${moneyText(context, change.abs())} '
                    'since ${shortDay(days.first.$1)}',
          style: context.text.bodyMedium?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 8),
        LineChart(
          [
            LineSeries(
              [for (final d in days) d.$2],
              context.shades.accent.soft,
              filled: true,
            ),
          ],
          height: 72,
          fromZero: false,
          ring: Brand.midnight,
          onTouch: (i) => setState(() => _touched = i),
          label: 'Your total over the last ${days.length} days',
        ),
      ],
    );
  }
}

/// What you have against what you owe, as two lengths side by side.
class _Split extends StatelessWidget {
  const _Split({required this.have, required this.owe});

  static const oweColor = Color(0xFF8FA9E8);

  final int have, owe;

  @override
  Widget build(BuildContext context) {
    // Keeps a small side visible.
    final share = owe == 0 ? 1.0 : (have / (have + owe)).clamp(.02, .98);
    Widget part(double share, Decoration decoration) => Expanded(
      flex: (share * 1000).round(),
      child: DecoratedBox(
        decoration: decoration,
        child: const SizedBox(height: 10),
      ),
    );
    return Row(
      children: [
        part(
          share,
          BoxDecoration(
            gradient: context.shades.accent.growth,
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        if (owe > 0) ...[
          const SizedBox(width: 3),
          part(
            1 - share,
            BoxDecoration(
              color: oweColor,
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ],
      ],
    );
  }
}

class _Side extends StatelessWidget {
  const _Side(this.label, this.amount, this.color);

  final String label;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: context.text.bodySmall?.copyWith(
                  color: const Color(0xFFC3CFE0),
                ),
              ),
            ),
          ],
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Amount(
            amount,
            style: context.text.titleMedium?.copyWith(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}

class _FlowTile extends StatelessWidget {
  const _FlowTile(this.label, this.amount, this.incoming);

  final String label;
  final int amount;
  final bool incoming;

  @override
  Widget build(BuildContext context) => Panel(
    onTap: () => open<void>(context, const Insights()),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              incoming ? Icons.south_west : Icons.north_east,
              size: 16,
              color: incoming
                  ? context.shades.moneyIn
                  : context.shades.moneyOut,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label, style: TextStyle(color: context.shades.quiet)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Amount(amount, style: context.text.titleLarge),
        ),
      ],
    ),
  );
}
