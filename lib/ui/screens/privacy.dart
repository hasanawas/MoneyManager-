import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The same privacy policy that is published with the source code.
class PrivacyPolicy extends StatefulWidget {
  const PrivacyPolicy({super.key});

  @override
  State<PrivacyPolicy> createState() => _PrivacyPolicyState();
}

class _PrivacyPolicyState extends State<PrivacyPolicy> {
  final _text = rootBundle.loadString('PRIVACY.md');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Privacy policy')),
    body: FutureBuilder(
      future: _text,
      builder: (context, snapshot) => SelectionArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            // The first block is the title, already in the bar above.
            for (final block
                in (snapshot.data ?? '').trim().split('\n\n').skip(1))
              Padding(
                padding: EdgeInsets.only(top: block.startsWith('## ') ? 20 : 8),
                child: block.startsWith('## ')
                    ? Text(block.substring(3), style: context.text.titleMedium)
                    : Text(block, style: context.text.bodyLarge),
              ),
          ],
        ),
      ),
    ),
  );
}
