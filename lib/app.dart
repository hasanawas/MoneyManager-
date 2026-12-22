import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'data/vault.dart';
import 'ui/screens/home.dart';
import 'ui/screens/welcome.dart';
import 'ui/theme.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/lock_gate.dart';

/// Opens the encrypted data, then shows the app or says what went wrong.
class Launcher extends StatefulWidget {
  const Launcher({super.key});

  @override
  State<Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<Launcher> {
  MoneyStore? _store;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() => _error = null);
    try {
      final store = MoneyStore(await Vault.open());
      if (mounted) setState(() => _store = store);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_store case final store?) return WalletWiseApp(store: store);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: moneyTheme(Brightness.light),
      darkTheme: moneyTheme(Brightness.dark),
      home: _error == null
          ? const ColoredBox(color: Brand.midnight)
          : _CannotOpen(
              keyLost: _error is UnreadableData,
              onRetry: _open,
              onStartAgain: () async {
                await Vault.setAside();
                await _open();
              },
            ),
    );
  }
}

class _CannotOpen extends StatelessWidget {
  const _CannotOpen({
    required this.keyLost,
    required this.onRetry,
    required this.onStartAgain,
  });

  final bool keyLost;
  final VoidCallback onRetry;
  final VoidCallback onStartAgain;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              EmptyState(
                icon: Icons.lock_reset,
                title: 'We couldn’t open your data',
                body: keyLost
                    ? 'This phone no longer has the key that unlocks it. This can '
                          'happen after a phone reset. You can start again and restore '
                          'a backup from Settings.'
                    : 'Try again, or restart your phone. If it keeps happening, you '
                          'can start again and restore a backup from Settings.',
                action: 'Try again',
                onAction: onRetry,
              ),
              TextButton(
                onPressed: () async {
                  if (await confirm(
                    context,
                    title: 'Start again?',
                    body:
                        'The app opens empty. The locked data stays on this phone, '
                        'but the app can’t read it any more.',
                    action: 'Start again',
                  )) {
                    onStartAgain();
                  }
                },
                child: const Text('Start again'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class WalletWiseApp extends StatelessWidget {
  const WalletWiseApp({super.key, required this.store});

  final MoneyStore store;

  @override
  Widget build(BuildContext context) => Money(
    store: store,
    child: Builder(
      builder: (context) {
        final store = Money.of(context);
        return MaterialApp(
          title: 'Wallet Wise',
          debugShowCheckedModeBanner: false,
          theme: moneyTheme(Brightness.light, Accent.named(store.accentName)),
          darkTheme: moneyTheme(
            Brightness.dark,
            Accent.named(store.accentName),
          ),
          themeMode: ThemeMode.values.asNameMap()[store.themeName],
          builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
            value: const SystemUiOverlayStyle(
              systemNavigationBarColor: Colors.transparent,
            ),
            child: LockGate(child: child!),
          ),
          home: store.onboarded ? const Home() : const Welcome(),
        );
      },
    ),
  );
}
