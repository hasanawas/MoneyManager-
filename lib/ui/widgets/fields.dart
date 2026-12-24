import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/money.dart';
import '../../data/models.dart';
import '../theme.dart';
import 'common.dart';

/// Lets only amounts be typed, with a minus sign where one makes sense.
class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    required this.controller,
    required this.label,
    this.helper,
    this.required = true,
    this.signed = false,
    this.large = false,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? helper;
  final bool required;
  final bool signed;
  final bool large;
  final bool autofocus;

  static int? read(Currency c, String text) {
    final t = text.trim();
    final negative = t.startsWith('-') || t.startsWith('−');
    final value = c.parse(negative ? t.substring(1) : t);
    return value == null ? null : (negative ? -value : value);
  }

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  final _focus = FocusNode();
  Animation<double>? _arriving;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.autofocus || _arriving != null) return;
    // The keyboard waits until the screen is in place. Both moving at once
    // stutters.
    _arriving = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    if (_arriving!.isCompleted) {
      _focus.requestFocus();
    } else {
      _arriving!.addStatusListener(_arrived);
    }
  }

  void _arrived(AnimationStatus status) {
    if (!status.isCompleted) return;
    _arriving!.removeStatusListener(_arrived);
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _arriving?.removeStatusListener(_arrived);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currency = Money.of(context).currency;
    return TextFormField(
      controller: widget.controller,
      focusNode: _focus,
      keyboardType: TextInputType.numberWithOptions(
        decimal: true,
        signed: widget.signed,
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(widget.signed ? r'[0-9.,\-−]' : r'[0-9.,]'),
        ),
      ],
      style: widget.large
          ? context.text.headlineSmall?.copyWith(fontFeatures: tabular)
          : const TextStyle(fontFeatures: tabular),
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helper,
        helperMaxLines: 3,
        prefixText: '${currency.symbol} ',
      ),
      validator: (text) {
        if (text!.trim().isEmpty) {
          return widget.required ? 'Enter an amount' : null;
        }
        final value = AmountField.read(currency, text);
        if (value == null) return 'Enter an amount such as 1250.50';
        if (widget.required && !widget.signed && value == 0) {
          return 'Enter more than zero';
        }
        return null;
      },
    );
  }
}

/// A field that opens something to choose from instead of a keyboard.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.error,
    this.icon = Icons.expand_more,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;
  final String? error;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          suffixIcon: Icon(icon),
        ),
        child: value == null
            ? null
            : Text(value!, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}

Future<Account?> pickAccount(
  BuildContext context, {
  required String title,
  required bool Function(Account) where,
}) {
  final options = Money.read(context).activeAccounts.where(where).toList();
  return showModalBottomSheet<Account>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(title, style: context.text.titleLarge),
            const SizedBox(height: 8),
            for (final a in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconBubble(accountIcon(a.type)),
                title: Text(accountTitle(a)),
                subtitle: Text(a.typeLabel),
                trailing: Amount(Money.of(context).balance(a)),
                onTap: () => Navigator.pop(context, a),
              ),
            if (options.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No account fits here yet. Add one from the Accounts tab.',
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Asks for one amount in a sheet. Null when dismissed.
Future<int?> askAmount(
  BuildContext context, {
  required String title,
  required String label,
  String? helper,
  int? initial,
  bool signed = false,
  bool allowZero = false,
}) {
  final currency = Money.read(context).currency;
  final controller = TextEditingController(
    text: initial == null
        ? ''
        : '${initial < 0 ? '-' : ''}${currency.editable(initial.abs())}',
  );
  final form = GlobalKey<FormState>();
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      void submit() {
        if (!form.currentState!.validate()) return;
        Navigator.pop(
          context,
          AmountField.read(currency, controller.text) ?? 0,
        );
      }

      return SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: context.text.titleLarge),
                const SizedBox(height: 16),
                AmountField(
                  controller: controller,
                  label: label,
                  helper: helper,
                  signed: signed,
                  required: !allowZero,
                  large: true,
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                ActionButton(label: 'Save', onPressed: submit),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A day still to come, which can be left out.
class DueField extends StatelessWidget {
  const DueField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: PickerField(
          label: label,
          value: value == null ? null : longDay(value!),
          icon: Icons.calendar_today_outlined,
          onTap: () async {
            final today = Money.read(context).today;
            final from = value?.isBefore(today) ?? false ? value! : today;
            final picked = await showDatePicker(
              context: context,
              initialDate: value ?? addDays(today, 30),
              firstDate: from,
              lastDate: DateTime(today.year + 50),
            );
            if (picked != null) onChanged(dayOf(picked));
          },
        ),
      ),
      if (value != null)
        IconButton(
          tooltip: 'Clear date',
          icon: const Icon(Icons.close),
          onPressed: () => onChanged(null),
        ),
    ],
  );
}
