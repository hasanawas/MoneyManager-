import 'package:material_ui/material_ui.dart';

import '../../data/store.dart';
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

enum HomeTab {
  overview('Overview', Icons.home_outlined),
  activity('Activity', Icons.receipt_long_outlined),
  accounts('Accounts', Icons.account_balance_wallet_outlined),
  plan('Plan', Icons.event_note_outlined),
  reports('Reports', Icons.insert_chart_outlined);

  const HomeTab(this.label, this.icon);
  final String label;
  final IconData icon;

  /// Overview leads to the settings, so it is always among them.
  static List<HomeTab> shown(MoneyStore store) => switch (store.tabs) {
    null => values,
    final names => {
      for (final n in names) ?values.asNameMap()[n],
      overview,
    }.toList(),
  };
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  /// Null until one is chosen: the app opens on the first in the bar.
  HomeTab? _chosen;

  /// Tabs are made when first opened, so the app starts quickly.
  final _opened = <HomeTab>{};

  void _show(HomeTab tab) => setState(() => _chosen = tab);

  void _seeActivity(List<HomeTab> tabs) => tabs.contains(HomeTab.activity)
      ? _show(HomeTab.activity)
      : open<void>(context, Scaffold(appBar: AppBar(), body: const Activity()));

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final tabs = HomeTab.shown(store);
    final tab = tabs.contains(_chosen) ? _chosen! : tabs.first;
    _opened.add(tab);
    final hasAccounts = store.activeAccounts.isNotEmpty;
    final (label, screen) = switch (tab) {
      HomeTab.reports => ('New report', const ReportForm()),
      _ when hasAccounts && tab != HomeTab.accounts => (
        'Add',
        const TransactionForm(),
      ),
      _ => ('Add account', const AccountForm()),
    };
    return PopScope(
      canPop: tab == tabs.first,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _show(tabs.first);
      },
      child: Scaffold(
        body: IndexedStack(
          index: tab.index,
          children: [
            for (final t in HomeTab.values)
              // Each tab is painted on its own, so one can't slow another.
              _opened.contains(t)
                  ? RepaintBoundary(
                      child: switch (t) {
                        HomeTab.overview => Overview(
                          onSeeActivity: () => _seeActivity(tabs),
                        ),
                        HomeTab.activity => const Activity(),
                        HomeTab.accounts => const Accounts(),
                        HomeTab.plan => const Plan(),
                        HomeTab.reports => const Reports(),
                      },
                    )
                  : const SizedBox.shrink(),
          ],
        ),
        floatingActionButton: tab == HomeTab.plan
            ? null
            : FloatingActionButton.extended(
                backgroundColor: context.shades.accent.strong,
                foregroundColor: Brand.midnight,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.add),
                label: Text(label),
                onPressed: () => open<void>(context, screen),
              ),
        // A bar needs at least two places to go.
        bottomNavigationBar: tabs.length < 2
            ? null
            // Five labels only fit side by side up to a point.
            : MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.1,
                child: NavigationBar(
                  selectedIndex: tabs.indexOf(tab),
                  onDestinationSelected: (i) => _show(tabs[i]),
                  destinations: [
                    for (final t in tabs)
                      NavigationDestination(icon: Icon(t.icon), label: t.label),
                  ],
                ),
              ),
      ),
    );
  }
}
