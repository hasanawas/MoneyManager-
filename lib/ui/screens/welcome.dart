import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/google_backup.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';
import 'backup_actions.dart';
import 'google_backup_page.dart';

class Welcome extends StatefulWidget {
  const Welcome({super.key});

  @override
  State<Welcome> createState() => _WelcomeState();
}

class _WelcomeState extends State<Welcome> {
  late Currency _currency = _guess();

  static Currency _guess() {
    final country = PlatformDispatcher.instance.locale.countryCode;
    // Sri Lanka's phones are often set to a US or UK language.
    if (DateTime.now().timeZoneOffset ==
            const Duration(hours: 5, minutes: 30) &&
        country != 'IN') {
      return Currency.byCode('LKR');
    }
    final code = NumberFormat.simpleCurrency(
      locale: PlatformDispatcher.instance.locale.toString(),
    ).currencyName;
    return Currency.byCode(code ?? 'USD');
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: lightStatusBar,
    child: Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.shades.accent.horizon),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 48),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 24),
                        const WalletSymbol(size: 88),
                        const SizedBox(height: 20),
                        Text(
                          'Wallet Wise',
                          style: context.text.displaySmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Money Manager',
                          style: context.text.titleLarge?.copyWith(
                            color: context.shades.accent.soft,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'See your bank accounts, cards and cash in one place. '
                          'Your data is encrypted and stays on this phone.',
                          style: context.text.bodyLarge?.copyWith(
                            color: const Color(0xFFD5DEEB),
                          ),
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Material(
                            color: Colors.white.withValues(alpha: .1),
                            borderRadius: BorderRadius.circular(12),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              title: const Text('Your currency'),
                              subtitle: Text(
                                '${_currency.name} (${_currency.code})',
                              ),
                              textColor: Colors.white,
                              iconColor: Colors.white,
                              trailing: const Icon(Icons.expand_more),
                              onTap: () async {
                                final c = await pickCurrency(
                                  context,
                                  _currency,
                                );
                                if (c != null) setState(() => _currency = c);
                              },
                            ),
                          ),
                          const SizedBox(height: 16),
                          ActionButton(
                            label: 'Get started',
                            onPressed: () => Money.read(context)
                              ..setSetting('currency', _currency.code)
                              ..setSetting('onboarded', '1'),
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 52),
                            ),
                            onPressed: () => restoreBackup(context),
                            child: const Text('Restore a backup'),
                          ),
                          if (!kIsWeb)
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: Colors.white,
                                minimumSize: const Size(0, 52),
                              ),
                              onPressed: () => restoreFromGoogle(
                                context,
                                GoogleBackup(Money.read(context)),
                              ),
                              child: const Text('Restore from Google'),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// With [decimals] set, offers only currencies that split the same way.
Future<Currency?> pickCurrency(BuildContext context, Currency current) =>
    showModalBottomSheet<Currency>(
      context: context,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .7,
        builder: (context, controller) => ListView(
          controller: controller,
          children: [
            for (final c in Currency.all)
              ListTile(
                title: Text(c.name),
                subtitle: Text(c.code),
                trailing: c.code == current.code
                    ? const Icon(Icons.check)
                    : Text(c.symbol),
                onTap: () => Navigator.pop(context, c),
              ),
          ],
        ),
      ),
    );
