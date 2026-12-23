import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/common.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'activity.dart';
import 'overview.dart';
import 'plan.dart';
import 'report_form.dart';
import 'reports.dart';
import 'transaction_form.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;

  /// Tabs are made when first opened, so the app starts quickly.
  final _opened = {0};

  void _show(int tab) => setState(() {
    _tab = tab;
    _opened.add(tab);
  });

  @override
  Widget build(BuildContext context) {
    final hasAccounts = Money.of(context).activeAccounts.isNotEmpty;
    final (label, screen) = switch (_tab) {
      4 => ('New report', const ReportForm()),
      _ when hasAccounts && _tab != 2 => ('Add', const TransactionForm()),
      _ => ('Add account', const AccountForm()),
    };
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _show(0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            for (final (i, screen) in [
              Overview(onSeeActivity: () => _show(1)),
              const Activity(),
              const Accounts(),
              const Plan(),
              const Reports(),
            ].indexed)
              // Each tab is painted on its own, so one can't slow another.
              _opened.contains(i)
                  ? RepaintBoundary(child: screen)
                  : const SizedBox.shrink(),
          ],
        ),
        floatingActionButton: _tab == 3
            ? null
            : FloatingActionButton.extended(
                backgroundColor: context.shades.accent.strong,
                foregroundColor: Brand.midnight,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.add),
                label: Text(label),
                onPressed: () => open<void>(context, screen),
              ),
        // Five labels only fit side by side up to a point.
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.1,
          child: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: _show,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                label: 'Overview',
              ),
              NavigationDestination(
                icon: Icon(Icons.receipt_long_outlined),
                label: 'Activity',
              ),
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                label: 'Accounts',
              ),
              NavigationDestination(
                icon: Icon(Icons.event_note_outlined),
                label: 'Plan',
              ),
              NavigationDestination(
                icon: Icon(Icons.insert_chart_outlined),
                label: 'Reports',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
