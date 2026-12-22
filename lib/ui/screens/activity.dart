import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/tx_tile.dart';

class Activity extends StatefulWidget {
  const Activity({super.key});

  @override
  State<Activity> createState() => _ActivityState();
}

class _ActivityState extends State<Activity> {
  final _search = TextEditingController();
  TxKind? _kind;
  Account? _account;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final query = _search.text.trim().toLowerCase();
    final amountQuery = store.currency.parse(query);

    bool matches(Tx t) {
      if (_kind != null && t.kind != _kind) return false;
      if (_account != null && !t.touches(_account!.id)) return false;
      if (query.isEmpty) return true;
      return t.payee.toLowerCase().contains(query) ||
          t.note.toLowerCase().contains(query) ||
          (store.category(t.categoryId)?.name.toLowerCase().contains(query) ??
              false) ||
          (amountQuery != null && t.amount.abs() == amountQuery);
    }

    final days = <DateTime, List<Tx>>{};
    for (final t in store.transactions.where(matches)) {
      (days[t.date] ??= []).add(t);
    }
    final entries = days.entries.toList();
    final filtered = query.isNotEmpty || _kind != null || _account != null;

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              'Activity',
              style: context.text.headlineSmall?.copyWith(fontSize: 28),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search names, notes or amounts',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              spacing: 8,
              children: [
                for (final k in [
                  TxKind.expense,
                  TxKind.income,
                  TxKind.transfer,
                ])
                  FilterChip(
                    label: Text(k.label),
                    showCheckmark: false,
                    selected: _kind == k,
                    onSelected: (on) => setState(() => _kind = on ? k : null),
                  ),
                FilterChip(
                  label: Text(_account?.name ?? 'Any account'),
                  showCheckmark: false,
                  selected: _account != null,
                  onSelected: (_) async {
                    if (_account != null) {
                      return setState(() => _account = null);
                    }
                    final a = await pickAccount(
                      context,
                      title: 'Show one account',
                      where: (_) => true,
                    );
                    if (a != null && mounted) setState(() => _account = a);
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? SingleChildScrollView(
                    child: Center(
                      child: EmptyState(
                        icon: filtered
                            ? Icons.search_off
                            : Icons.receipt_long_outlined,
                        title: filtered ? 'No matches' : 'No transactions yet',
                        body: filtered
                            ? 'Try another word, or clear a filter.'
                            : 'What you spend, receive and move shows up here.',
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 104),
                    itemCount: entries.length,
                    itemBuilder: (context, i) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                          child: Text(
                            friendlyDay(entries[i].key, store.today),
                            style: context.text.titleSmall?.copyWith(
                              color: context.shades.quiet,
                            ),
                          ),
                        ),
                        TxPanel(entries[i].value),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
