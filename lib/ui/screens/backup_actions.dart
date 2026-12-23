import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/dates.dart';
import '../../data/backup.dart';
import '../../data/google_backup.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Shares a temporary file, then deletes it.
Future<bool> _shareFile(String name, List<int> bytes, String type) async {
  if (kIsWeb) {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: type)],
        fileNameOverrides: [name],
      ),
    );
    return true;
  }
  final dir = await (await getTemporaryDirectory()).createTemp('share');
  try {
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    final result = await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: type)]),
    );
    return result.status != ShareResultStatus.dismissed;
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<void> exportSpreadsheet(BuildContext context) async {
  final store = Money.read(context);
  final go = await confirm(
    context,
    title: 'Export to a spreadsheet?',
    body: 'Anyone who gets this file can read your transactions. It has no password.',
    action: 'Export',
  );
  if (!go) return;
  if (!context.mounted) return;
  await shareReport(
    context,
    'wallet-wise-${isoDay(store.today)}.csv',
    () async => csvBytes(store.toCsv()),
    'text/csv',
  );
}

/// The mark at the start makes Excel read accented letters correctly.
List<int> csvBytes(String csv) => [0xEF, 0xBB, 0xBF, ...utf8.encode(csv)];

Future<void> shareReport(
  BuildContext context,
  String name,
  Future<List<int>> Function() make,
  String type,
) async {
  try {
    await _shareFile(name, await make(), type);
  } catch (_) {
    if (context.mounted) notify(context, 'We couldn’t share that. Try again.');
  }
}

Future<void> makeBackup(BuildContext context) async {
  final store = Money.read(context);
  final password = await askBackupPassword(context, creating: true);
  if (password == null || !context.mounted) return;
  try {
    final bytes = await busy(
      context,
      'Encrypting your backup',
      () => sealBackup(store.export(), password),
    );
    final sent = await _shareFile(
      'wallet-wise-${isoDay(store.today)}.wwbackup',
      bytes,
      'application/octet-stream',
    );
    if (sent) store.setSetting('last_backup', isoDay(store.today));
  } catch (_) {
    if (context.mounted) {
      notify(context, 'We couldn’t make a backup. Try again.');
    }
  }
}

Future<void> restoreBackup(BuildContext context) async {
  final store = Money.read(context);
  final Uint8List bytes;
  try {
    final file = await FilePicker.pickFile();
    if (file == null) return;
    bytes = await file.readAsBytes();
  } catch (_) {
    if (context.mounted) notify(context, 'We couldn’t read that file.');
    return;
  }
  if (!context.mounted) return;
  await restoreWith(context, (password) async {
    store
      ..import(await openBackup(bytes, password))
      ..setSetting('onboarded', '1');
  });
}

/// Asks before replacing anything, then for the password. True once restored.
Future<bool> restoreWith(
  BuildContext context,
  Future<void> Function(String password) restore,
) async {
  if (Money.read(context).accounts.isNotEmpty) {
    final go = await confirm(
      context,
      title: 'Replace what’s here?',
      body: 'Everything in the app now is replaced by the backup. You can’t undo this.',
      action: 'Replace',
    );
    if (!go || !context.mounted) return false;
  }
  final password = await askBackupPassword(context, creating: false);
  if (password == null || !context.mounted) return false;
  String message;
  var done = false;
  try {
    await busy(context, 'Opening your backup', () => restore(password));
    done = true;
    message = 'Backup restored';
  } on WrongPassword {
    message = 'That password doesn’t open this backup. Nothing was changed.';
  } on GoogleProblem catch (problem) {
    message = googleMessage(problem);
  } catch (_) {
    message = 'That isn’t a backup this app can read. Nothing was changed.';
  }
  if (context.mounted) notify(context, message);
  return done;
}

String googleMessage(GoogleProblem problem) => switch (problem) {
  GoogleProblem.notAllowed =>
    'Google backup needs your permission. Nothing was changed.',
  GoogleProblem.offline => 'We couldn’t reach Google. Check your internet.',
  GoogleProblem.unavailable =>
    'Google didn’t accept that. Check that your Google storage isn’t full, '
        'then try again.',
};

Future<String?> askBackupPassword(
  BuildContext context, {
  required bool creating,
}) => showDialog<String>(
  context: context,
  builder: (_) => _PasswordDialog(creating: creating),
);

Future<T> busy<T>(
  BuildContext context,
  String message,
  Future<T> Function() work,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await work();
  } finally {
    navigator.pop();
  }
}

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.creating});

  final bool creating;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  bool _hidden = true;

  @override
  void dispose() {
    _first.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState!.validate()) Navigator.pop(context, _first.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.creating ? 'Choose a backup password' : 'Backup password',
    ),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.creating) ...[
              Text(
                'You need this password to restore the backup. Nobody can recover '
                'it for you, so keep it somewhere safe.',
                style: TextStyle(color: context.shades.quiet),
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _first,
              autofocus: true,
              obscureText: _hidden,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              validator: (s) => widget.creating && s!.length < 8
                  ? 'Use at least 8 characters'
                  : s!.isEmpty
                  ? 'Enter the password'
                  : null,
              onFieldSubmitted: widget.creating ? null : (_) => _submit(),
            ),
            if (widget.creating) ...[
              const SizedBox(height: 12),
              TextFormField(
                obscureText: _hidden,
                enableSuggestions: false,
                autocorrect: false,
                decoration: const InputDecoration(labelText: 'Type it again'),
                validator: (s) =>
                    s == _first.text ? null : 'The passwords don’t match',
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _submit,
        child: Text(widget.creating ? 'Back up' : 'Restore'),
      ),
    ],
  );
}
