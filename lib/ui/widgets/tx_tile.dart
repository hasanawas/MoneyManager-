import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../screens/loans.dart';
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
      TxKind.adjustment || TxKind.loan => tx.kind.label,
      _ => category?.name ?? 'Other',
    };
    final where = tx.kind == TxKind.transfer
        ? '${from?.name} to ${to?.name}'
        : from?.name ?? '';
    final details = [
      if (showDate) friendlyDay(tx.date, store.today),
      if (tx.payee.isNotEmpty && category != null)
        store.categoryName(category.id),
      if (tx.kind == TxKind.loan) tx.amount < 0 ? 'Lent or paid' : 'Received',
      where,
    ].join(' · ');
    // On an account's own page it's about that account, or else the one the
    // money left. A debit card shows its bank account's.
    final about = seenFrom == tx.toAccountId && seenFrom != null
        ? to
        : store.account(tx.accountId);
    final after = store.showBalances && about != null
        ? store.balanceAfter(tx, about.id)
        : null;

    final incoming =
        tx.kind == TxKind.income ||
        (tx.kind == TxKind.transfer &&
            seenFrom != null &&
            seenFrom == tx.toAccountId);
    final shown = switch (tx.kind) {
      TxKind.adjustment || TxKind.loan => tx.amount,
      TxKind.transfer when seenFrom == null => tx.amount,
      _ => incoming ? tx.amount : -tx.amount,
    };

    final signed = tx.kind == TxKind.adjustment || tx.kind == TxKind.loan;
    final plus = incoming || signed;
    final style = context.text.titleSmall?.copyWith(
      color: incoming ? context.shades.positive : context.shades.ink,
      fontWeight: FontWeight.w600,
    );

    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      leading: IconBubble(switch (tx.kind) {
        TxKind.transfer => Icons.swap_horiz,
        TxKind.adjustment => Icons.tune,
        TxKind.loan => Icons.handshake_outlined,
        _ => categoryIcon(category),
      }, color: categoryColor(context, category)),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        details,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.shades.quiet),
      ),
      trailing: tx.originalAmount == null
          ? Amount(shown, plus: plus, style: style)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Amount(
                  shown < 0
                      ? -tx.originalAmount!.abs()
                      : tx.originalAmount!.abs(),
                  currency: Currency.byCode(tx.originalCurrency!),
                  plus: plus,
                  style: style,
                ),
                Amount(
                  shown,
                  plus: plus,
                  style: context.text.bodySmall?.copyWith(
                    color: context.shades.quiet,
                  ),
                ),
              ],
            ),
    );
    return InkWell(
      onTap: () => switch (tx.kind) {
        TxKind.adjustment => _showAdjustment(context),
        TxKind.loan => open<void>(context, LoanDetail(tx.loanId!)),
        _ => open<void>(context, TransactionForm(existing: tx)),
      },
      child: after == null
          ? tile
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tile,
                // Under the whole row, where a long amount has room.
                Padding(
                  padding: const EdgeInsets.fromLTRB(70, 0, 14, 10),
                  child: Text(
                    [
                      // A transfer names two accounts, so say which one this is.
                      if (tx.kind == TxKind.transfer && seenFrom == null)
                        '${about!.name}:',
                      if (about!.isCredit && after < 0)
                        'You owe ${moneyText(context, -after)}'
                      else
                        'Balance ${moneyText(context, after)}',
                    ].join(' '),
                    textAlign: TextAlign.end,
                    style: context.text.bodySmall?.copyWith(
                      color: context.shades.quiet,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ],
            ),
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
