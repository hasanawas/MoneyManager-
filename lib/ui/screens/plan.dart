import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'goals.dart';
import 'loans.dart';
import 'reminders.dart';

/// Budgets, savings goals, loans, and transactions that repeat.
class Plan extends StatelessWidget {
  const Plan({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final budgeted = store.categories.where(
      (c) => store.budgets.containsKey(c.id),
    );

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Text(
            'Plan',
            style: context.text.headlineSmall?.copyWith(fontSize: 28),
          ),
          SectionTitle(
            'Budgets for ${monthLabel(store.month())}',
            action: budgeted.isEmpty ? null : 'Add',
            onAction: () => _addBudget(context, store),
          ),
          if (budgeted.isEmpty)
            Panel(
              child: EmptyState(
                icon: Icons.pie_chart_outline,
                title: 'Give a category a limit',
                body: 'Pick what you want to spend in a month and see what’s left.',
                action: 'Set a budget',
                onAction: () => _addBudget(context, store),
              ),
            )
          else
            for (final c in budgeted) ...[
              BudgetPanel(c, store.spentOn(c.id), store.budgets[c.id]!),
              const SizedBox(height: 12),
            ],
          SectionTitle(
            'Savings goals',
            action: store.goals.isEmpty ? null : 'Add',
            onAction: () => open<void>(context, const GoalForm()),
          ),
          if (store.goals.isEmpty)
            Panel(
              child: EmptyState(
                icon: Icons.flag_outlined,
                title: 'Save for something',
                body:
                    'Name it, set the amount, and see how much to put aside each '
                    'month.',
                action: 'Set a goal',
                onAction: () => open<void>(context, const GoalForm()),
              ),
            )
          else
            for (final g in store.goals) ...[
              GoalPanel(g),
              const SizedBox(height: 12),
            ],
          SectionTitle(
            'Lent and borrowed',
            action: store.loans.isEmpty ? null : 'Add',
            onAction: () => open<void>(context, const LoanForm()),
          ),
          if (store.loans.isEmpty)
            Panel(
              child: EmptyState(
                icon: Icons.handshake_outlined,
                title: 'Remember who owes whom',
                body:
                    'Note money you lent or borrowed, and each part paid back.',
                action: 'Add one',
                onAction: () => open<void>(context, const LoanForm()),
              ),
            )
          else
            const LoanSummary(),
          const SectionTitle('Repeating'),
          if (store.recurring.isEmpty)
            const Panel(
              child: EmptyState(
                icon: Icons.repeat,
                title: 'Nothing repeats yet',
                body:
                    'When you add rent, a salary or a subscription, set Repeat and '
                    'the app adds it for you each time.',
              ),
            )
          else
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, r) in store.recurring.indexed) ...[
                    if (i > 0) const Divider(indent: 70),
                    _RepeatTile(r),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _addBudget(BuildContext context, MoneyStore store) async {
    final free = store.categories
        .where((c) => !c.income && !store.budgets.containsKey(c.id))
        .toList();
    final picked = await showModalBottomSheet<Category>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Budget for', style: context.text.titleLarge),
            ),
            for (final c in free)
              ListTile(
                leading: IconBubble(
                  categoryIcon(c),
                  color: categoryColor(context, c),
                ),
                title: Text(store.categoryName(c.id)),
                onTap: () => Navigator.pop(context, c),
              ),
          ],
        ),
      ),
    );
    if (picked != null && context.mounted) await _editBudget(context, picked);
  }
}

Future<void> _editBudget(BuildContext context, Category c) async {
  final store = Money.read(context);
  final current = store.budgets[c.id];
  final amount = await askAmount(
    context,
    title: '${store.categoryName(c.id)} budget',
    label: 'Each month',
    helper: current == null ? null : 'Clear the amount to remove this budget.',
    initial: current,
    allowZero: current != null,
  );
  if (amount == null) return;
  store.setBudget(c.id, amount);
  if (amount > 0 && context.mounted) await offerReminders(context);
}

class BudgetPanel extends StatelessWidget {
  const BudgetPanel(this.category, this.spent, this.budget, {super.key});

  final Category category;
  final int spent, budget;

  @override
  Widget build(BuildContext context) {
    final left = budget - spent;
    final near = left >= 0 && spent >= budget * .8;
    final color = left < 0
        ? context.shades.alert
        : near
        ? context.shades.warn
        : context.shades.moneyIn;
    return Panel(
      onTap: () => _editBudget(context, category),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                categoryIcon(category),
                color: categoryColor(context, category) ?? context.shades.quiet,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  Money.of(context).categoryName(category.id),
                  style: context.text.titleMedium,
                ),
              ),
              Text(
                '${(spent * 100 / budget).round()}%',
                style: const TextStyle(fontFeatures: tabular),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Meter(spent / budget, color: color),
          const SizedBox(height: 10),
          Row(
            children: [
              if (left < 0 || near) ...[
                Icon(
                  left < 0 ? Icons.error_outline : Icons.info_outline,
                  size: 18,
                  color: color,
                ),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  left < 0
                      ? '${moneyText(context, -left)} over ${moneyText(context, budget)}'
                      : '${moneyText(context, left)} left of ${moneyText(context, budget)}',
                  style: TextStyle(
                    color: left < 0 || near ? color : context.shades.quiet,
                    fontFeatures: tabular,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RepeatTile extends StatelessWidget {
  const _RepeatTile(this.r);

  final Recurring r;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final t = r.template;
    final category = store.category(t.categoryId);
    final name = t.payee.isNotEmpty ? t.payee : category?.name ?? 'Transfer';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(
        r.paused
            ? Icons.pause
            : t.kind == TxKind.transfer
            ? Icons.swap_horiz
            : categoryIcon(category),
        color: r.paused ? null : categoryColor(context, category),
      ),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        r.paused
            ? 'Paused'
            : '${r.repeat.label}, next ${daysBetween(store.today, r.next) == 1 ? 'tomorrow' : shortDay(r.next)}',
        style: TextStyle(color: context.shades.quiet),
      ),
      trailing: Amount(
        t.kind == TxKind.expense ? -t.amount : t.amount,
        plus: t.kind == TxKind.income,
        style: context.text.titleSmall,
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        builder: (sheet) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, style: context.text.titleLarge),
              const SizedBox(height: 8),
              ListTile(
                leading: Icon(r.paused ? Icons.play_arrow : Icons.pause),
                title: Text(r.paused ? 'Resume' : 'Pause'),
                onTap: () {
                  Navigator.pop(sheet);
                  store.setRecurringPaused(r, !r.paused);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: context.shades.alert,
                ),
                title: const Text('Stop repeating'),
                subtitle: const Text('Transactions already added stay.'),
                onTap: () {
                  Navigator.pop(sheet);
                  store.deleteRecurring(r.id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
