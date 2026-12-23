import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/photo.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/common.dart';

/// The person's picture and name. Both stay on the phone, like all the data.
class Profile extends StatefulWidget {
  const Profile({super.key});

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  late final _name = TextEditingController(text: Money.read(context).ownerName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final store = Money.read(context);
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      store.photo = await squarePhoto(await file.readAsBytes());
    } catch (_) {
      if (mounted) notify(context, 'We couldn’t open that picture.');
    }
  }

  void _save() {
    Money.read(context).setSetting('name', _name.text.trim());
    Navigator.pop(context);
    notify(context, 'Saved');
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Your profile')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Center(child: Avatar(store, size: 120)),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _pick,
                        child: Text(
                          store.photo == null
                              ? 'Add a picture'
                              : 'Change picture',
                        ),
                      ),
                      if (store.photo != null)
                        TextButton(
                          onPressed: () => store.photo = null,
                          child: const Text('Remove'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _name,
                    maxLength: 30,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Your name (optional)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Only you see this. It stays on your phone and in your backups.',
                    style: TextStyle(color: context.shades.quiet),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: ActionButton(label: 'Save', onPressed: _save),
            ),
          ],
        ),
      ),
    );
  }
}
