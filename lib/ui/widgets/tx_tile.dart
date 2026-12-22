import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../screens/transaction_form.dart';
import '../theme.dart';
import 'common.dart';

class TxTile extends StatelessWidget {
  const TxTile(this.tx, {super.key, this.seenFrom, this.showDate = false});

  final Tx tx;

  /// The account whose page this is on, which decides the sign of a transfer.
  final String? seenFrom;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final category = store.category(tx.categoryId);
    final from = store.account(tx.cardId ?? tx.accountId);
    final to = store.account(tx.toAccountId);

    final title = switch (tx.kind) {
      _ when tx.payee.isNotEmpty => tx.payee,
      TxKind.transfer => to?.isCredit ?? false ? 'Card payment' : 'Transfer',
      TxKind.adjustment => 'Balance update',
      _ => category?.name ?? 'Other',
    };
    final where = tx.kind == TxKind.transfer
        ? '${from?.name} to ${to?.name}'
        : from?.name ?? '';
    final details = [
      if (showDate) friendlyDay(tx.date, store.today),
      if (tx.payee.isNotEmpty && category != null) category.name,
      where,
    ].join(' · ');

    final incoming =
        tx.kind == TxKind.income ||
        (tx.kind == TxKind.transfer &&
            seenFrom != null &&
            seenFrom == tx.toAccountId);
    final shown = switch (tx.kind) {
      TxKind.adjustment => tx.amount,
      TxKind.transfer when seenFrom == null => tx.amount,
      _ => incoming ? tx.amount : -tx.amount,
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(switch (tx.kind) {
        TxKind.transfer => Icons.swap_horiz,
        TxKind.adjustment => Icons.tune,
        _ => categoryIcon(category),
      }),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        details,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.shades.quiet),
      ),
      trailing: Amount(
        shown,
        plus: incoming || tx.kind == TxKind.adjustment,
        style: context.text.titleSmall?.copyWith(
          color: incoming ? context.shades.positive : context.shades.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: () => tx.kind == TxKind.adjustment
          ? _showAdjustment(context)
          : open(context, TransactionForm(existing: tx)),
    );
  }

  Future<void> _showAdjustment(BuildContext context) async {
    final store = Money.read(context);
    final remove = await confirm(
      context,
      title: 'Balance update',
      body:
          'On ${longDay(tx.date)} you set the balance of '
          '${store.account(tx.accountId)?.name} to match the real one. '
          'Removing this puts the old balance back.',
      action: 'Remove',
    );
    if (remove && context.mounted) deleteWithUndo(context, tx);
  }
}

void deleteWithUndo(BuildContext context, Tx tx) {
  final store = Money.read(context)..deleteTransaction(tx.id);
  notify(context, 'Deleted', undo: () => store.saveTransaction(tx));
}

/// Transactions in one panel with lines between them.
class TxPanel extends StatelessWidget {
  const TxPanel(this.txs, {super.key, this.seenFrom, this.showDate = false});

  final List<Tx> txs;
  final String? seenFrom;
  final bool showDate;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Column(
      children: [
        for (final (i, t) in txs.indexed) ...[
          if (i > 0) const Divider(indent: 70),
          TxTile(t, seenFrom: seenFrom, showDate: showDate),
        ],
      ],
    ),
  );
}
