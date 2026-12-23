import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'common.dart';

class BarRow {
  const BarRow(
    this.label,
    this.amount, {
    this.icon,
    this.iconColor,
    this.note,
    this.onTap,
  });

  final String label;
  final int amount;
  final IconData? icon;
  final Color? iconColor;
  final String? note;
  final VoidCallback? onTap;
}

/// Amounts with a bar each, measured against the largest.
class RankedBars extends StatelessWidget {
  const RankedBars(
    this.rows, {
    super.key,
    this.total,
    this.color,
    this.shares = true,
  });

  final List<BarRow> rows;

  /// What the shares are of, when [rows] leaves some out.
  final int? total;
  final Color? color;

  /// Whether to show each row's part of the whole.
  final bool shares;

  @override
  Widget build(BuildContext context) {
    final whole = total ?? rows.fold<int>(0, (sum, r) => sum + r.amount);
    final largest = rows.fold<int>(1, (m, r) => r.amount > m ? r.amount : m);
    final quiet = TextStyle(color: context.shades.quiet, fontFeatures: tabular);
    return Column(
      children: [
        for (final r in rows)
          InkWell(
            onTap: r.onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (r.icon != null) ...[
                        Icon(
                          r.icon,
                          size: 20,
                          color: r.iconColor ?? context.shades.quiet,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          r.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (shares && whole > 0 && r.note == null)
                        Text(
                          '${(r.amount * 100 / whole).round()}%  ',
                          style: quiet,
                        ),
                      Amount(
                        r.amount,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (r.onTap != null)
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: context.shades.quiet,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Meter(
                    r.amount / largest,
                    color: color ?? context.shades.moneyOut,
                    track: Colors.transparent,
                  ),
                  if (r.note != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      shares && whole > 0
                          ? '${(r.amount * 100 / whole).round()}% · ${r.note}'
                          : r.note!,
                      style: context.text.bodySmall?.merge(quiet),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Spending per category id, largest first.
class CategoryBars extends StatelessWidget {
  const CategoryBars(this.spending, {super.key, this.limit});

  final Map<String, int> spending;
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    return RankedBars(total: spending.values.fold<int>(0, (a, b) => a + b), [
      for (final e in spending.entries.take(limit ?? spending.length))
        BarRow(
          store.category(e.key)?.name ?? 'Other',
          e.value,
          icon: categoryIcon(store.category(e.key)),
          iconColor: categoryColor(context, store.category(e.key)),
        ),
    ]);
  }
}
