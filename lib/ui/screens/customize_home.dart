import 'package:material_ui/material_ui.dart';

import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum HomeSection {
  month('This month', 'Money in and money out'),
  upcoming('Coming up', 'Card payments and repeating transactions'),
  spending('Where it went', 'Your biggest spending categories'),
  latest('Latest', 'Your five newest transactions'),
  accounts('Accounts', 'Every balance'),
  budgets('Budgets', 'What’s left this month'),
  reports('Reports', 'Totals from your own reports');

  const HomeSection(this.label, this.about);
  final String label, about;

  static List<HomeSection> shown(MoneyStore store) =>
      switch (store.homeSections) {
        null => [month, upcoming, spending, latest],
        final names => [for (final n in names) ?values.asNameMap()[n]],
      };
}

class CustomizeHome extends StatefulWidget {
  const CustomizeHome({super.key});

  @override
  State<CustomizeHome> createState() => _CustomizeHomeState();
}

class _CustomizeHomeState extends State<CustomizeHome> {
  late final Set<HomeSection> _on;
  late final List<HomeSection> _order;

  @override
  void initState() {
    super.initState();
    final shown = HomeSection.shown(Money.read(context));
    _on = {...shown};
    _order = {...shown, ...HomeSection.values}.toList();
  }

  void _save() => Money.read(
    context,
  ).setSetting('home', _order.where(_on.contains).map((s) => s.name).join(','));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your home screen')),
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
          'Switch parts on or off, and drag them into the order you like.',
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
            child: Panel(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                secondary: ReorderableDragStartListener(
                  index: i,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(
                      Icons.drag_handle,
                      semanticLabel: 'Drag to move',
                    ),
                  ),
                ),
                title: Text(s.label),
                subtitle: Text(s.about),
                value: _on.contains(s),
                onChanged: (on) {
                  setState(() => on ? _on.add(s) : _on.remove(s));
                  _save();
                },
              ),
            ),
          ),
      ],
    ),
  );
}
