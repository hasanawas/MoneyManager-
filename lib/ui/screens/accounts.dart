import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'account_detail.dart';

class Accounts extends StatelessWidget {
  const Accounts({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final money = store.activeAccounts.where(
      (a) => !a.isCredit && !a.isDebitCard,
    );
    final debit = store.activeAccounts.where((a) => a.isDebitCard);
    final archived = store.accounts.where((a) => a.archived);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        children: [
          Text(
            'Accounts',
            style: context.text.headlineSmall?.copyWith(fontSize: 28),
          ),
          if (store.accounts.isEmpty)
            const EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No accounts yet',
              body: 'Add a bank account, card, digital wallet or your cash.',
            ),
          if (money.isNotEmpty) ...[
            const SectionTitle('Bank, savings and cash'),
            _AccountList(money.toList()),
          ],
          if (store.creditCards.isNotEmpty) ...[
            const SectionTitle('Credit cards'),
            for (final c in store.creditCards) ...[
              CreditCardFace(
                c,
                onTap: () => open<void>(context, AccountDetail(c.id)),
              ),
              const SizedBox(height: 12),
            ],
          ],
          if (debit.isNotEmpty) ...[
            const SectionTitle('Debit cards'),
            _AccountList(debit.toList()),
          ],
          if (archived.isNotEmpty) ...[
            const SectionTitle('Archived'),
            _AccountList(archived.toList()),
          ],
        ],
      ),
    );
  }
}

class _AccountList extends StatelessWidget {
  const _AccountList(this.accounts);

  final List<Account> accounts;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    return Panel(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          for (final (i, a) in accounts.indexed) ...[
            if (i > 0) const Divider(indent: 70),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: Brand.accountStyle(a.style),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(accountIcon(a.type), color: Colors.white, size: 21),
              ),
              title: Text(
                accountTitle(a),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                a.isDebitCard
                    ? 'Spends from ${store.account(a.linkedAccountId)?.name}'
                    : a.typeLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.shades.quiet),
              ),
              trailing: a.isDebitCard
                  ? const Icon(Icons.chevron_right)
                  : Amount(store.balance(a), style: context.text.titleSmall),
              onTap: () => open<void>(context, AccountDetail(a.id)),
            ),
          ],
        ],
      ),
    );
  }
}

class CreditCardFace extends StatelessWidget {
  const CreditCardFace(this.card, {super.key, this.onTap});

  final Account card;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final status = Money.of(context).statusOf(card);
    final limit = card.creditLimit;
    final soft = Colors.white.withValues(alpha: .85);
    return Material(
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(gradient: Brand.accountStyle(card.style)),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        card.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (card.last4.isNotEmpty)
                      Text(
                        '·· ${card.last4}',
                        style: TextStyle(color: soft, fontFeatures: tabular),
                      ),
                  ],
                ),
                const SizedBox(height: 28),
                Text(
                  status.owed < 0 ? 'In credit' : 'You owe',
                  style: TextStyle(color: soft),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Amount(
                    status.owed.abs(),
                    style: context.text.headlineSmall?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
                if (limit != null && limit > 0) ...[
                  const SizedBox(height: 14),
                  Meter(
                    status.owed / limit,
                    color: context.shades.accent.soft,
                    track: Colors.white.withValues(alpha: .25),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    status.available! < 0
                        ? '${moneyText(context, -status.available!)} over your limit'
                        : '${moneyText(context, status.available!)} left '
                              'of ${moneyText(context, limit)}',
                    style: TextStyle(color: soft, fontFeatures: tabular),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
