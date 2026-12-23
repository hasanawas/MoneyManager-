import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/store.dart';
import 'ui/screens/home.dart';
import 'ui/screens/welcome.dart';
import 'ui/theme.dart';
import 'ui/widgets/common.dart';
import 'ui/widgets/lock_gate.dart';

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
