import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/phone_reminders.dart';
import '../../data/reminders.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';

/// Offers reminders the first time there is something to be reminded of.
Future<void> offerReminders(BuildContext context) async {
  final store = Money.read(context);
  if (reminderChoice(store) != null) return;
  final yes = await confirm(
    context,
    title: 'Want reminders?',
    body:
        'Your phone can tell you before a payment is due and when a budget runs '
        'low. You can change this in Settings.',
    action: 'Turn on',
  );
  if (!context.mounted) return;
  if (yes) {
    await _turnOn(context, store);
  } else {
    store.setSetting('reminders', const ReminderChoice().toJson());
  }
}

Future<void> _turnOn(BuildContext context, MoneyStore store) async {
  final allowed = await PhoneReminders.allow();
  final choice = reminderChoice(store) ?? const ReminderChoice();
  store.setSetting('reminders', choice.copyWith(on: allowed).toJson());
  if (!allowed && context.mounted) {
    notify(
      context,
      'Allow notifications for Wallet Wise in your phone’s settings first.',
    );
  }
}

class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key});

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    if (reminderChoice(Money.read(context))?.on ?? false) {
      PhoneReminders.allowed().then((yes) {
        if (mounted) setState(() => _blocked = !yes);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final choice = reminderChoice(store) ?? const ReminderChoice();
    void save(ReminderChoice c) => store.setSetting('reminders', c.toJson());
    final next = remindersFor(store, DateTime.now()).take(5).toList();
    final time = TimeOfDay(
      hour: choice.minute ~/ 60,
      minute: choice.minute % 60,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: SwitchListTile(
              title: const Text('Reminders'),
              subtitle: const Text('Your phone makes these itself, offline'),
              value: choice.on,
              onChanged: (on) async {
                if (!on) return save(choice.copyWith(on: false));
                await _turnOn(context, store);
                if (mounted) setState(() => _blocked = false);
              },
            ),
          ),
          if (choice.on && _blocked) ...[
            const SizedBox(height: 12),
            Text(
              'Notifications are switched off for this app. Allow them in your '
              'phone’s settings to get reminders.',
              style: TextStyle(color: context.shades.warn),
            ),
          ],
          if (choice.on) ...[
            const SectionTitle('Remind me about'),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final k in ReminderKind.values)
                    SwitchListTile(
                      title: Text(k.label),
                      subtitle: Text(k.about),
                      value: !choice.off.contains(k),
                      onChanged: (on) => save(
                        choice.copyWith(
                          off: on
                              ? choice.off.difference({k})
                              : {...choice.off, k},
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SectionTitle('When'),
            Wrap(
              spacing: 8,
              children: [
                for (final (days, label) in const [
                  (0, 'On the day'),
                  (1, '1 day before'),
                  (2, '2 days before'),
                  (3, '3 days before'),
                  (5, '5 days before'),
                  (7, '1 week before'),
                ])
                  FilterChip(
                    label: Text(label),
                    showCheckmark: false,
                    selected: choice.daysBefore.contains(days),
                    // The last one stays, or there'd be no reminders at all.
                    onSelected: (on) => on
                        ? save(
                            choice.copyWith(
                              daysBefore: {...choice.daysBefore, days},
                            ),
                          )
                        : choice.daysBefore.length > 1
                        ? save(
                            choice.copyWith(
                              daysBefore: choice.daysBefore.difference({days}),
                            ),
                          )
                        : null,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            PickerField(
              label: 'Around',
              value: time.format(context),
              icon: Icons.schedule,
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: time,
                );
                if (picked != null) {
                  save(
                    choice.copyWith(minute: picked.hour * 60 + picked.minute),
                  );
                }
              },
            ),
            const SectionTitle('Next ones'),
            if (next.isEmpty)
              Text(
                'Nothing is due soon. Add a due day to a credit card, or make a '
                'payment repeat.',
                style: TextStyle(color: context.shades.quiet),
              )
            else
              Panel(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    for (final (i, r) in next.indexed) ...[
                      if (i > 0) const Divider(indent: 16),
                      ListTile(
                        title: Text(r.title),
                        subtitle: Text(
                          '${friendlyDay(dayOf(r.at), store.today)}: ${r.body}',
                          style: TextStyle(color: context.shades.quiet),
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
