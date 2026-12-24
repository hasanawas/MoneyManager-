import 'package:material_ui/material_ui.dart';

import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home.dart';

enum HomeSection {
  month('This month', 'Money in and money out'),
  pace('Spending so far', 'This month against the one before'),
  upcoming('Coming up', 'Card payments, loans and repeating transactions'),
  spending('Where it went', 'Your spending by category'),
  insights('Good to know', 'What changed and what to watch'),
  latest('Latest', 'Your five newest transactions'),
  accounts('Accounts', 'Every balance'),
  budgets('Budgets', 'What’s left this month'),
  goals('Savings goals', 'How far along you are'),
  loans('Lent and borrowed', 'Who owes you, and whom you owe'),
  reports('Reports', 'Totals from your own reports');

  const HomeSection(this.label, this.about);
  final String label, about;

  static List<HomeSection> shown(MoneyStore store) =>
      switch (store.homeSections) {
        null => [month, pace, upcoming, spending, insights, latest],
        final names => [for (final n in names) ?values.asNameMap()[n]],
      };
}

class CustomizeHome extends StatelessWidget {
  const CustomizeHome({super.key});

  @override
  Widget build(BuildContext context) => _Arrange(
    title: 'Your home screen',
    about: 'Switch parts on or off, and drag them into the order you like.',
    all: HomeSection.values,
    shown: HomeSection.shown(Money.read(context)),
    label: (s) => (s.label, s.about, null),
    onChanged: (names) =>
        Money.read(context).setSetting('home', names.join(',')),
  );
}

class CustomizeTabs extends StatelessWidget {
  const CustomizeTabs({super.key});

  @override
  Widget build(BuildContext context) => _Arrange(
    title: 'Your menu bar',
    about:
        'Switch pages on or off, and drag them into order. The app opens on the '
        'first one.',
    all: HomeTab.values,
    shown: HomeTab.shown(Money.read(context)),
    always: HomeTab.overview,
    label: (t) => (
      t.label,
      t == HomeTab.overview ? 'Always on, because Settings is there' : null,
      t.icon,
    ),
    onChanged: (names) =>
        Money.read(context).setSetting('tabs', names.join(',')),
  );
}

/// A list to switch on and off and drag into order.
class _Arrange<T extends Enum> extends StatefulWidget {
  const _Arrange({
    required this.title,
    required this.about,
    required this.all,
    required this.shown,
    required this.label,
    required this.onChanged,
    this.always,
  });

  final String title, about;
  final List<T> all, shown;

  /// Can't be switched off.
  final T? always;
  final (String, String?, IconData?) Function(T) label;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_Arrange<T>> createState() => _ArrangeState<T>();
}

class _ArrangeState<T extends Enum> extends State<_Arrange<T>> {
  late final Set<T> _on = {...widget.shown};
  late final List<T> _order = {...widget.shown, ...widget.all}.toList();

  void _save() =>
      widget.onChanged([for (final s in _order.where(_on.contains)) s.name]);

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: ReorderableListView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      buildDefaultDragHandles: false,
      header: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(
          widget.about,
          style: TextStyle(color: context.shades.quiet),
        ),
      ),
      onReorderItem: (from, to) {
        setState(() => _order.insert(to, _order.removeAt(from)));
        _save();
      },
      children: [
        for (final (i, s) in _order.indexed)
          Padding(
            key: ValueKey(s),
            padding: const EdgeInsets.only(bottom: 8),
            child: _tile(i, s),
          ),
      ],
    ),
  );

  Widget _tile(int i, T s) {
    final (title, about, icon) = widget.label(s);
    return Panel(
      padding: EdgeInsets.zero,
      child: SwitchListTile(
        secondary: ReorderableDragStartListener(
          index: i,
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Icon(Icons.drag_handle, semanticLabel: 'Drag to move'),
          ),
        ),
        title: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20),
              const SizedBox(width: 10),
            ],
            Expanded(child: Text(title)),
          ],
        ),
        subtitle: about == null ? null : Text(about),
        value: _on.contains(s),
        onChanged: s == widget.always
            ? null
            : (on) {
                setState(() => on ? _on.add(s) : _on.remove(s));
                _save();
              },
      ),
    );
  }
}
