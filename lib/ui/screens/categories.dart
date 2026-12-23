import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Adds a category, or changes [existing]. Gives its id once saved.
Future<String?> editCategory(
  BuildContext context, {
  Category? existing,
  required bool income,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _CategorySheet(existing: existing, income: income),
);

class Categories extends StatelessWidget {
  const Categories({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Categories')),
    body: ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text(
          'Tap one to rename it, change its icon or color, or delete it. Drag to reorder.',
          style: TextStyle(color: context.shades.quiet),
        ),
        for (final income in [false, true]) ...[
          SectionTitle(
            income ? 'Income' : 'Expenses',
            action: 'Add',
            onAction: () => editCategory(context, income: income),
          ),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: _list(context, income),
          ),
        ],
      ],
    ),
  );

  Widget _list(BuildContext context, bool income) {
    final store = Money.of(context);
    final all = store.categories.where((c) => c.income == income).toList();
    // "Other" stays last, so it has no handle.
    final movable = all.where((c) => !c.isFallback).toList();

    Widget tile(Category c, {Widget? handle}) => ListTile(
      key: ValueKey(c.id),
      leading: IconBubble(categoryIcon(c), color: categoryColor(context, c)),
      title: Text(c.name),
      trailing: handle,
      onTap: () => editCategory(context, existing: c, income: income),
    );

    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) => store.moveCategory(movable[from], to),
      footer: Column(
        children: [for (final c in all.where((c) => c.isFallback)) tile(c)],
      ),
      children: [
        for (final (i, c) in movable.indexed)
          tile(
            c,
            handle: ReorderableDragStartListener(
              index: i,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.drag_handle, semanticLabel: 'Drag to move'),
              ),
            ),
          ),
      ],
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({this.existing, required this.income});

  final Category? existing;
  final bool income;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late String _icon = widget.existing?.icon ?? 'other';
  late String? _color = widget.existing?.color;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final store = Money.read(context);
    final name = _name.text.trim();
    final taken = store.categories.any(
      (c) =>
          c.id != widget.existing?.id &&
          c.income == widget.income &&
          c.name.toLowerCase() == name.toLowerCase(),
    );
    if (name.isEmpty || taken) {
      setState(
        () => _error = taken ? 'You already have this one' : 'Give it a name',
      );
      return;
    }
    final id = widget.existing?.id ?? newId();
    store.saveCategory(
      Category(
        id: id,
        name: name,
        income: widget.income,
        icon: _icon,
        color: _color,
      ),
    );
    Navigator.pop(context, id);
  }

  Future<void> _delete() async {
    final c = widget.existing!;
    if (await confirm(
          context,
          title: 'Delete ${c.name}?',
          body: 'Its transactions move to Other. Its budget is removed.',
          action: 'Delete',
        ) &&
        mounted) {
      Money.read(context).deleteCategory(c);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.existing;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    c == null ? 'New category' : 'Edit category',
                    style: context.text.titleLarge,
                  ),
                ),
                if (c != null && !c.isFallback)
                  IconButton(
                    tooltip: 'Delete',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: 30,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: _error,
                counterText: '',
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in categoryIcons.entries)
                  IconButton(
                    tooltip: e.key,
                    isSelected: e.key == _icon,
                    style: IconButton.styleFrom(
                      backgroundColor: e.key == _icon
                          ? context.shades.tint
                          : null,
                      side: BorderSide(
                        color: e.key == _icon
                            ? context.shades.accentInk
                            : context.shades.line,
                      ),
                    ),
                    icon: Icon(e.value),
                    onPressed: () => setState(() => _icon = e.key),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Color', style: context.text.titleSmall),
            Wrap(
              children: [
                for (final tone in [null, ...Tone.values])
                  IconButton(
                    tooltip: tone?.label ?? 'Same as the app',
                    isSelected: tone?.name == _color,
                    icon: CircleAvatar(
                      radius: 15,
                      backgroundColor:
                          tone?.ink(context) ?? context.shades.accentInk,
                      child: tone?.name == _color
                          ? Icon(
                              Icons.check,
                              size: 18,
                              color: context.shades.page,
                            )
                          : tone == null
                          ? Icon(
                              Icons.auto_awesome_outlined,
                              size: 16,
                              color: context.shades.page,
                            )
                          : null,
                    ),
                    onPressed: () => setState(() => _color = tone?.name),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            ActionButton(label: 'Save', onPressed: _save),
          ],
        ),
      ),
    );
  }
}
