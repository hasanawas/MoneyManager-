import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import '../widgets/tx_tile.dart';
import 'account_form.dart';
import 'accounts.dart';
import 'import_page.dart';
import 'overview.dart' show dueText;
import 'transaction_form.dart';

class AccountDetail extends StatelessWidget {
  const AccountDetail(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final a = store.account(id);
    // Gone while this page slides away.
    if (a == null) return const Scaffold();
    final txs = store.transactions.where((t) => t.touches(id)).toList();
    final status = a.isCredit ? store.statusOf(a) : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(a.name),
        actions: [
          IconButton(
            tooltip: 'Edit account',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => open<void>(context, AccountForm(existing: a)),
          ),
          PopupMenuButton<VoidCallback>(
            onSelected: (run) => run(),
            itemBuilder: (_) => [
              if (!a.archived)
                PopupMenuItem(
                  value: () => importFile(context, account: a),
                  child: const Text('Import transactions'),
                ),
              PopupMenuItem(
                value: () => _setArchived(context, a, !a.archived),
                child: Text(a.archived ? 'Bring back' : 'Archive'),
              ),
              if (!store.isUsed(id))
                PopupMenuItem(
                  value: () async {
                    if (await confirm(
                          context,
                          title: 'Delete ${a.name}?',
                          body: 'This account has no transactions. You can’t undo this.',
                          action: 'Delete',
                        ) &&
                        context.mounted) {
                      Navigator.pop(context);
                      store.deleteAccount(id);
                    }
                  },
                  child: const Text('Delete'),
                ),
            ],
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverList.list(
              children: [
                if (a.isCredit) CreditCardFace(a) else _BalanceFace(a),
                if (status?.statementDate case final statement?) ...[
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(
                      children: [
                        _Fact(
                          'Still to pay from ${shortDay(statement)} statement',
                          status!.due,
                        ),
                        if (status.due > 0 && status.dueDate != null) ...[
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              dueText(status.dueDate!, store.today),
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: status.overdue(store.today)
                                    ? context.shades.alert
                                    : daysBetween(
                                            store.today,
                                            status.dueDate!,
                                          ) <=
                                          3
                                    ? context.shades.warn
                                    : context.shades.quiet,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        _Fact('Spent since then', status.unbilled),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (!a.archived)
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: a.isCredit
                            ? FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: context.shades.accent.strong,
                                  foregroundColor: Brand.midnight,
                                ),
                                onPressed: () => open<void>(
                                  context,
                                  TransactionForm(
                                    kind: TxKind.transfer,
                                    toAccount: a,
                                    amount: status!.due > 0
                                        ? status.due
                                        : status.owed,
                                  ),
                                ),
                                child: const Text('Pay card'),
                              )
                            : FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: context.shades.accent.strong,
                                  foregroundColor: Brand.midnight,
                                ),
                                onPressed: () => open<void>(
                                  context,
                                  TransactionForm(account: a),
                                ),
                                child: const Text('Add transaction'),
                              ),
                      ),
                      if (a.holdsMoney)
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 52),
                            ),
                            onPressed: () => _updateBalance(context, a),
                            child: const Text('Update balance'),
                          ),
                        ),
                    ],
                  ),
                const SectionTitle('Transactions'),
                if (txs.isEmpty)
                  const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Nothing here yet',
                    body: 'Transactions on this account show up here.',
                  ),
              ],
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: DecoratedSliver(
              decoration: BoxDecoration(
                color: context.shades.card,
                borderRadius: BorderRadius.circular(20),
              ),
              sliver: SliverList.separated(
                itemCount: txs.length,
                separatorBuilder: (_, _) => const Divider(indent: 70),
                itemBuilder: (_, i) => Material(
                  type: MaterialType.transparency,
                  child: TxTile(txs[i], seenFrom: id, showDate: true),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _setArchived(BuildContext context, Account a, bool archived) {
    final store = Money.read(context)
      ..saveAccount(a.copyWith(archived: archived));
    notify(
      context,
      archived
          ? 'Archived. It no longer counts in your total.'
          : '${a.name} is back in your total.',
      undo: () => store.saveAccount(a),
    );
  }

  Future<void> _updateBalance(BuildContext context, Account a) async {
    final store = Money.read(context);
    final now = store.balance(a);
    final value = await askAmount(
      context,
      title: 'Update balance',
      label: a.isCredit ? 'What you owe now' : 'Real balance now',
      helper:
          'Use this when the app and your bank disagree. The difference is noted, '
          'but not counted as spending.',
      initial: a.isCredit ? -now : now,
      signed: true,
    );
    if (value != null) store.updateBalance(a, a.isCredit ? -value : value);
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.amount);

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      Amount(amount, style: context.text.titleMedium),
    ],
  );
}

class _BalanceFace extends StatelessWidget {
  const _BalanceFace(this.a);

  final Account a;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final soft = Colors.white.withValues(alpha: .85);
    final linked = store.account(a.linkedAccountId);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: Brand.accountStyle(a.style),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(accountIcon(a.type), color: soft, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  linked == null ? a.typeLabel : 'Spends from ${linked.name}',
                  style: TextStyle(color: soft),
                ),
              ),
              if (a.last4.isNotEmpty)
                Text(
                  '·· ${a.last4}',
                  style: TextStyle(color: soft, fontFeatures: tabular),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Amount(
              store.balance(a),
              style: context.text.displaySmall?.copyWith(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
