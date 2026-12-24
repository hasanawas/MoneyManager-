import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';

/// Gives every screen the store, and redraws it when the data changes.
class Money extends InheritedNotifier<MoneyStore> {
  const Money({super.key, required MoneyStore store, required super.child})
    : super(notifier: store);

  static MoneyStore of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Money>()!.notifier!;

  /// For use in callbacks, where redrawing doesn't matter.
  static MoneyStore read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<Money>()!.notifier!;
}

/// An amount, hidden when the person chose to hide amounts.
class Amount extends StatelessWidget {
  const Amount(
    this.minor, {
    super.key,
    this.style,
    this.plus = false,
    this.currency,
  });

  final int minor;
  final TextStyle? style;
  final bool plus;

  /// When it isn't the app's own.
  final Currency? currency;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    return Text(
      store.hideAmounts
          ? '••••'
          : (currency ?? store.currency).format(minor, plus: plus),
      semanticsLabel: store.hideAmounts ? 'Amount hidden' : null,
      maxLines: 1,
      style: (style ?? const TextStyle()).copyWith(fontFeatures: tabular),
    );
  }
}

String moneyText(BuildContext context, int minor) {
  final store = Money.of(context);
  return store.hideAmounts ? '••••' : store.currency.format(minor);
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.shades.card,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: context.shades.line),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: action == null
        ? const EdgeInsets.only(top: 24, bottom: 8)
        : const EdgeInsets.only(top: 14),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: context.text.titleMedium),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconBubble(icon, size: 56),
        const SizedBox(height: 16),
        Text(
          title,
          style: context.text.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          body,
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(color: context.shades.quiet),
        ),
        if (action != null) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: onAction, child: Text(action!)),
        ],
      ],
    ),
  );
}

class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.size = 42, this.color});

  final IconData icon;
  final double size;

  /// Null for the app's highlight color.
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color?.withValues(alpha: .15) ?? context.shades.tint,
      borderRadius: BorderRadius.circular(size * .32),
    ),
    child: Icon(
      icon,
      size: size * .5,
      color: color ?? context.shades.accentInk,
    ),
  );
}

/// A bar filled to [value], from 0 to 1.
class Meter extends StatelessWidget {
  const Meter(this.value, {super.key, this.color, this.track, this.height = 8});

  final double value;
  final Color? color;
  final Color? track;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: ColoredBox(
        color: track ?? context.shades.line,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0, 1).toDouble(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color ?? context.shades.moneyIn,
              borderRadius: BorderRadius.circular(height / 2),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The main button of a screen, in the brand's emerald gradient.
class ActionButton extends StatelessWidget {
  const ActionButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onPressed == null ? .5 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: context.shades.accent.growth,
        borderRadius: BorderRadius.circular(999),
      ),
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          backgroundColor: Colors.transparent,
          disabledBackgroundColor: Colors.transparent,
          foregroundColor: Brand.midnight,
          disabledForegroundColor: Brand.midnight,
          shadowColor: Colors.transparent,
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    ),
  );
}

void notify(BuildContext context, String message, {VoidCallback? undo}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        persist: false,
        action: undo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: undo),
      ),
    );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.shades.alert),
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<T?> open<T>(BuildContext context, Widget screen) {
  // Left up, it would cover the next screen's main button.
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  return Navigator.push<T>(context, MaterialPageRoute(builder: (_) => screen));
}

IconData accountIcon(AccountType type) => switch (type) {
  AccountType.bank => Icons.account_balance_outlined,
  AccountType.savings => Icons.savings_outlined,
  AccountType.cash => Icons.payments_outlined,
  AccountType.creditCard => Icons.credit_card,
  AccountType.debitCard => Icons.credit_card_outlined,
  AccountType.wallet => Icons.account_balance_wallet_outlined,
  AccountType.other => Icons.folder_outlined,
};

const categoryIcons = {
  'cart': Icons.shopping_cart_outlined,
  'food': Icons.restaurant,
  'car': Icons.directions_bus_outlined,
  'home': Icons.home_outlined,
  'bill': Icons.receipt_long_outlined,
  'phone': Icons.wifi,
  'health': Icons.medical_services_outlined,
  'bag': Icons.shopping_bag_outlined,
  'fun': Icons.movie_outlined,
  'school': Icons.school_outlined,
  'family': Icons.family_restroom,
  'travel': Icons.flight_outlined,
  'gift': Icons.card_giftcard,
  'bank': Icons.account_balance_outlined,
  'other': Icons.more_horiz,
  'work': Icons.work_outline,
  'store': Icons.storefront_outlined,
  'savings': Icons.savings_outlined,
  'refund': Icons.undo,
  'pet': Icons.pets_outlined,
  'sport': Icons.fitness_center,
  'fuel': Icons.local_gas_station_outlined,
  'coffee': Icons.local_cafe_outlined,
  'tools': Icons.build_outlined,
};

IconData categoryIcon(Category? c) =>
    categoryIcons[c?.icon] ?? Icons.more_horiz;

/// The color given to a category, if any.
Color? categoryColor(BuildContext context, Category? c) =>
    Tone.values.asNameMap()[c?.color]?.ink(context);

String accountTitle(Account a) =>
    a.last4.isEmpty ? a.name : '${a.name} ·· ${a.last4}';
