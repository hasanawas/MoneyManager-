import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/google_backup.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'backup_actions.dart';

String googleBackupState(MoneyStore store) {
  final last = store.lastGoogleBackup;
  if (!store.googleBackupOn) return 'Off';
  if (last == null) return 'On';
  return 'Last backup ${friendlyDay(last, store.today).toLowerCase()}';
}

class GoogleBackupPage extends StatefulWidget {
  const GoogleBackupPage({super.key, this.google});

  final GoogleBackup? google;

  @override
  State<GoogleBackupPage> createState() => _GoogleBackupPageState();
}

class _GoogleBackupPageState extends State<GoogleBackupPage> {
  late final _google = widget.google ?? GoogleBackup(Money.read(context));

  Future<void> _turnOn() async {
    final found = await _findBackups(context, _google);
    if (found == null || !mounted) return;
    if (found.isNotEmpty) {
      final restore = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('You already have a backup'),
          content: Text(
            'The newest one in your Google Drive is from ${_when(found.first)}. '
            'Restore it, or keep what’s on this phone and back that up?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep this phone’s'),
            ),
          ],
        ),
      );
      if (restore == null || !mounted) return;
      if (restore &&
          !await restoreWith(
            context,
            (password) => _google.restore(found.first, password),
          )) {
        return;
      }
      if (!mounted) return;
    }
    final password = await askBackupPassword(context, creating: true);
    if (password == null || !mounted) return;
    await _tryGoogle(
      context,
      'Backing up',
      () => _google.turnOn(password),
      done: 'Google backup is on',
    );
  }

  Future<void> _turnOff() async {
    await _google.turnOff();
    if (mounted) {
      notify(
        context,
        'Google backup is off. Your old backups are still there.',
      );
    }
  }

  Future<void> _deleteAll() async {
    final go = await confirm(
      context,
      title: 'Delete your Google backups?',
      body:
          'This deletes every Wallet Wise backup in your Google Drive and turns '
          'Google backup off. What’s on this phone stays.',
      action: 'Delete',
    );
    if (!go || !mounted) return;
    await _tryGoogle(context, 'Deleting your backups', () async {
      await _google.connect();
      await _google.deleteAll();
    }, done: 'Your Google backups are deleted');
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final on = store.googleBackupOn;
    return Scaffold(
      appBar: AppBar(title: const Text('Google backup')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_outlined),
                  title: const Text('Back up to Google'),
                  subtitle: Text(googleBackupState(store)),
                  value: on,
                  onChanged: (on) => on ? _turnOn() : _turnOff(),
                ),
                if (on)
                  ListTile(
                    leading: const Icon(Icons.backup_outlined),
                    title: const Text('Back up now'),
                    onTap: () => _tryGoogle(context, 'Backing up', () async {
                      await _google.connect();
                      await _google.backUp();
                    }, done: 'Backed up to Google'),
                  ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Restore from Google'),
                  onTap: () => restoreFromGoogle(context, _google),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline),
                  title: const Text('Delete Google backups'),
                  onTap: _deleteAll,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'This is optional. The app works the same without it.\n\n'
            'When it’s on, opening the app with internet saves one backup a day '
            'to a hidden folder in your own Google Drive, and the '
            '${GoogleBackup.keep} newest are kept. They’re encrypted with your '
            'password before they leave this phone, so not even Google can read '
            'them. The app can’t see anything else in your Google account.',
            style: context.text.bodyMedium?.copyWith(
              color: context.shades.quiet,
            ),
          ),
        ],
      ),
    );
  }
}

/// Lets the person pick one of their backups and brings it back.
Future<void> restoreFromGoogle(
  BuildContext context,
  GoogleBackup google,
) async {
  final found = await _findBackups(context, google);
  if (found == null || !context.mounted) return;
  if (found.isEmpty) {
    notify(context, 'There’s no Wallet Wise backup in that Google account.');
    return;
  }
  final file = await showModalBottomSheet<GoogleFile>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Text(
              'Which backup?',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          for (final f in found)
            ListTile(
              leading: const Icon(Icons.cloud_download_outlined),
              title: Text(_when(f)),
              subtitle: f == found.first ? const Text('Newest') : null,
              onTap: () => Navigator.pop(context, f),
            ),
        ],
      ),
    ),
  );
  if (file == null || !context.mounted) return;
  await restoreWith(context, (password) => google.restore(file, password));
}

String _when(GoogleFile f) => DateFormat('d MMM y, h:mm a').format(f.created);

/// Null when Google couldn't be reached, after saying why.
Future<List<GoogleFile>?> _findBackups(
  BuildContext context,
  GoogleBackup google,
) async {
  List<GoogleFile>? found;
  await _tryGoogle(context, 'Connecting to Google', () async {
    await google.connect();
    found = await google.list();
  });
  return found;
}

Future<void> _tryGoogle(
  BuildContext context,
  String message,
  Future<void> Function() work, {
  String? done,
}) async {
  String? result;
  try {
    await busy(context, message, work);
    result = done;
  } on GoogleProblem catch (problem) {
    result = googleMessage(problem);
  } on Exception catch (_) {
    result = 'That didn’t work. Try again.';
  }
  if (result != null && context.mounted) notify(context, result);
}
