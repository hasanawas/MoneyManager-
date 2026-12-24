import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/google_backup.dart';
import '../../data/phone_lock.dart';
import '../../data/reminders.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/common.dart';
import 'backup_actions.dart';
import 'categories.dart';
import 'change_currency.dart';
import 'customize_home.dart';
import 'google_backup_page.dart';
import 'exports.dart';
import 'import_page.dart';
import 'privacy.dart';
import 'profile.dart';
import 'reminders.dart';
import 'themes.dart';
import 'welcome.dart' show pickCurrency;

class Settings extends StatelessWidget {
  const Settings({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final backup = store.lastBackup;

    Widget group(List<Widget> rows) => Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(children: rows),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          group([
            ListTile(
              leading: Avatar(store, size: 48),
              title: Text(
                store.ownerName.isEmpty ? 'Your profile' : store.ownerName,
              ),
              subtitle: const Text('Picture and name'),
              onTap: () => open<void>(context, const Profile()),
            ),
          ]),
          const SectionTitle('Privacy'),
          group([
            SwitchListTile(
              secondary: const Icon(Icons.fingerprint),
              title: const Text('App lock'),
              subtitle: const Text(
                'Ask for your fingerprint, face or phone PIN',
              ),
              value: store.lockEnabled,
              onChanged: (on) => _setLock(context, on),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.visibility_off_outlined),
              title: const Text('Hide amounts'),
              value: store.hideAmounts,
              onChanged: (on) => store.setSetting('hide', on ? '1' : '0'),
            ),
          ]),
          const SectionTitle('Your data'),
          group([
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: const Text('Google backup'),
                subtitle: Text(googleBackupState(store)),
                onTap: () => open<void>(context, const GoogleBackupPage()),
              ),
            ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Back up to a file'),
              subtitle: Text(
                backup == null && store.googleBackupOn
                    ? 'Keep a copy anywhere you like'
                    : backup == null
                    ? 'No backup yet. If you lose this phone, your data goes with it.'
                    : 'Last backup ${friendlyDay(backup, store.today).toLowerCase()}',
              ),
              onTap: () => makeBackup(context),
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Restore from a file'),
              onTap: () => restoreBackup(context),
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('Export files'),
              subtitle: const Text(
                'PDF, Excel, Word or CSV, laid out your way',
              ),
              onTap: () => open<void>(context, const Exports()),
            ),
            ListTile(
              leading: const Icon(Icons.file_open_outlined),
              title: const Text('Import transactions'),
              subtitle: const Text('From an Excel or CSV file'),
              onTap: () => importFile(context),
            ),
          ]),
          const SectionTitle('Make it yours'),
          group([
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('Reminders'),
              subtitle: Text(
                reminderChoice(store)?.on ?? false
                    ? 'On'
                    : 'Know before a payment is due',
              ),
              onTap: () => open<void>(context, const RemindersPage()),
            ),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Theme'),
              subtitle: Text(
                '${context.shades.accent.label}, '
                '${switch (store.themeName) {
                  'light' => 'light',
                  'dark' => 'dark',
                  _ => 'light or dark like your phone',
                }}',
              ),
              onTap: () => open<void>(context, const Themes()),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: const Text('Your home screen'),
              onTap: () => open<void>(context, const CustomizeHome()),
            ),
            ListTile(
              leading: const Icon(Icons.view_week_outlined),
              title: const Text('Your menu bar'),
              onTap: () => open<void>(context, const CustomizeTabs()),
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: const Text('Month starts on'),
              subtitle: Text(
                store.monthStart == 1
                    ? 'Day 1. Pick your payday to match budgets and reports to it.'
                    : 'Day ${store.monthStart}. This month is ${store.month()}.',
              ),
              onTap: () => _setMonthStart(context),
            ),
            ListTile(
              leading: const Icon(Icons.sell_outlined),
              title: const Text('Categories'),
              onTap: () => open<void>(context, const Categories()),
            ),
            ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('Currency'),
              subtitle: Text('${store.currency.name} (${store.currency.code})'),
              onTap: () => _setCurrency(context),
            ),
            ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy policy'),
              onTap: () => open<void>(context, const PrivacyPolicy()),
            ),
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: const Text('Open-source licences'),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Wallet Wise Money Manager',
              ),
            ),
          ]),
          const SizedBox(height: 24),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: context.shades.alert,
              minimumSize: const Size(0, 48),
            ),
            onPressed: () async {
              if (await confirm(
                    context,
                    title: 'Erase everything?',
                    body:
                        'This deletes every account and transaction on this phone. '
                        'Only a backup can bring them back.'
                        '${store.lastGoogleBackup == null ? '' : ' Backups in your Google Drive stay there until you delete them.'}',
                    action: 'Erase',
                  ) &&
                  context.mounted) {
                Navigator.popUntil(context, (r) => r.isFirst);
                if (store.googleBackupOn) GoogleBackup(store).turnOff();
                store.eraseAll();
                PhoneLock.hideFromRecents(false);
              }
            },
            child: const Text('Erase all data'),
          ),
          const SizedBox(height: 12),
          Text(
            'Your data is encrypted on this phone. The app works without internet, '
            'and nothing is sent anywhere unless you share a file or turn on '
            'Google backup.',
            textAlign: TextAlign.center,
            style: context.text.bodySmall?.copyWith(
              color: context.shades.quiet,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _setLock(BuildContext context, bool on) async {
    final store = Money.read(context);
    if (on && !await PhoneLock.available()) {
      if (context.mounted) {
        notify(context, 'First set a screen lock in your phone’s settings.');
      }
      return;
    }
    // Asked both ways: turning it off must also take the owner.
    final result = await PhoneLock.ask(
      on ? 'Turn on app lock' : 'Turn off app lock',
    );
    if (result == UnlockResult.unlocked ||
        (!on && result == UnlockResult.noScreenLock)) {
      store.setSetting('lock', on ? '1' : '0');
      await PhoneLock.hideFromRecents(on);
    } else if (on && result == UnlockResult.noScreenLock && context.mounted) {
      notify(context, 'First set a screen lock in your phone’s settings.');
    }
  }

  Future<void> _setMonthStart(BuildContext context) async {
    final store = Money.read(context);
    final day = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => ListView(
        children: [
          for (var d = 1; d <= 28; d++)
            ListTile(
              title: Text('Day $d'),
              trailing: d == store.monthStart ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, d),
            ),
        ],
      ),
    );
    if (day != null) store.setSetting('month_start', '$day');
  }

  Future<void> _setCurrency(BuildContext context) async {
    final store = Money.read(context);
    final inUse = store.accounts.isNotEmpty;
    final picked = await pickCurrency(context, store.currency);
    if (picked == null ||
        picked.code == store.currency.code ||
        !context.mounted) {
      return;
    }
    if (inUse) return open<void>(context, ChangeCurrency(picked));
    store.setSetting('currency', picked.code);
  }
}
