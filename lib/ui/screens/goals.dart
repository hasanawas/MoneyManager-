import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// How far along a goal is, and what it takes to get there.
class GoalPanel extends StatelessWidget {
  const GoalPanel(this.goal, {super.key, this.link = true});

  final Goal goal;

  /// Off on the goal's own page.
  final bool link;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final saved = store.savedFor(goal.id);
    final left = goal.target - saved;
    final monthly = store.monthlyFor(goal);
    final late =
        left > 0 && goal.due != null && !goal.due!.isAfter(store.today);
    final quiet = TextStyle(color: context.shades.quiet, fontFeatures: tabular);
    return Panel(
      onTap: link ? () => open<void>(context, GoalDetail(goal.id)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                left <= 0 ? Icons.emoji_events_outlined : Icons.flag_outlined,
                color: left <= 0
                    ? context.shades.positive
                    : context.shades.quiet,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(goal.name, style: context.text.titleMedium)),
              Text(
                '${(saved * 100 / goal.target).floor().clamp(0, 100)}%',
                style: const TextStyle(fontFeatures: tabular),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Meter(saved / goal.target),
          const SizedBox(height: 10),
          Text(
            '${moneyText(context, saved)} of ${moneyText(context, goal.target)}',
            style: quiet,
          ),
          const SizedBox(height: 2),
          Text(
            left <= 0
                ? 'You made it'
                : late
                ? '${moneyText(context, left)} short on ${longDay(goal.due!)}'
                : monthly != null
                ? 'Put aside ${moneyText(context, monthly)} a month to have it '
                      'by ${longDay(goal.due!)}'
                : '${moneyText(context, left)} to go',
            style: left <= 0
                ? TextStyle(color: context.shades.positive)
                : late
                ? TextStyle(color: context.shades.warn)
                : null,
          ),
        ],
      ),
    );
  }
}

class GoalDetail extends StatelessWidget {
  const GoalDetail(this.id, {super.key});

  final String id;

  Future<void> _move(BuildContext context, {required bool out}) async {
    final store = Money.read(context);
    final amount = await askAmount(
      context,
      title: out ? 'Take money out' : 'Add money',
      label: 'Amount',
      helper: 'This keeps count for your goal. Your account balances stay as they are.',
    );
    if (amount == null) return;
    final saved = store.savedFor(id);
    // There can't be less than nothing in it.
    store.addToGoal(id, out ? -amount.clamp(0, saved) : amount);
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final goal = store.goal(id);
    // Gone while this page slides away.
    if (goal == null) return const Scaffold();
    final entries = store.entriesOf(id).toList();
    final saved = store.savedFor(id);

    return Scaffold(
      appBar: AppBar(
        title: Text(goal.name),
        actions: [
          IconButton(
            tooltip: 'Edit goal',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => open<void>(context, GoalForm(existing: goal)),
          ),
          IconButton(
            tooltip: 'Delete goal',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (await confirm(
                    context,
                    title: 'Delete ${goal.name}?',
                    body:
                        'The goal and its history go. Your accounts stay as they '
                        'are. You can’t undo this.',
                    action: 'Delete',
                  ) &&
                  context.mounted) {
                Navigator.pop(context);
                store.deleteGoal(id);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          GoalPanel(goal, link: false),
          const SizedBox(height: 16),
          ActionButton(
            label: 'Add money',
            onPressed: () => _move(context, out: false),
          ),
          if (saved > 0)
            TextButton(
              onPressed: () => _move(context, out: true),
              child: const Text('Take money out'),
            ),
          if (entries.isNotEmpty) ...[
            const SectionTitle('History'),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, e) in entries.indexed) ...[
                    if (i > 0) const Divider(indent: 16),
                    ListTile(
                      title: Text(friendlyDay(e.date, store.today)),
                      subtitle: Amount(
                        e.amount,
                        plus: true,
                        style: context.text.titleSmall,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          store.deleteGoalEntry(e.id);
                          notify(
                            context,
                            'Removed',
                            undo: () => store.saveGoalEntry(e),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class GoalForm extends StatefulWidget {
  const GoalForm({super.key, this.existing});

  final Goal? existing;

  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _saved = TextEditingController();
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    if (widget.existing case final g?) {
      _name.text = g.name;
      _target.text = Money.read(context).currency.editable(g.target);
      _due = g.due;
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _target, _saved]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = Money.read(context);
    final id = widget.existing?.id ?? newId();
    store.saveGoal(
      Goal(
        id: id,
        name: _name.text.trim(),
        target: store.currency.parse(_target.text)!,
        due: _due,
        createdAt:
            widget.existing?.createdAt ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
    final saved = store.currency.parse(_saved.text) ?? 0;
    if (saved > 0) store.addToGoal(id, saved);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.existing == null ? 'New goal' : 'Edit goal'),
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'What are you saving for?',
                hintText: 'New laptop',
              ),
              validator: (s) => s!.trim().isEmpty ? 'Give it a name' : null,
            ),
            const SizedBox(height: 14),
            AmountField(controller: _target, label: 'How much it takes'),
            const SizedBox(height: 14),
            DueField(
              label: 'By when (optional)',
              value: _due,
              onChanged: (d) => setState(() => _due = d),
            ),
            if (widget.existing == null) ...[
              const SizedBox(height: 14),
              AmountField(
                controller: _saved,
                label: 'Saved already (optional)',
                required: false,
              ),
            ],
            const SizedBox(height: 24),
            ActionButton(
              label: widget.existing == null ? 'Add goal' : 'Save',
              onPressed: _save,
            ),
          ],
        ),
      ),
    ),
  );
}
