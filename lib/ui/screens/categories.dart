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
  String? parentId,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _CategorySheet(
    existing: existing,
    income: income,
    parentId: existing?.parentId ?? parentId,
  ),
);

class Categories extends StatelessWidget {
  const Categories({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final unused = store.unusedCategories.length;
    return Scaffold(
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
            'Tap one to change or delete it. Tap + to add a subcategory. Drag to '
            'reorder.',
            style: TextStyle(color: context.shades.quiet),
          ),
          if (unused > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.cleaning_services_outlined),
                label: Text('Remove $unused you haven’t used'),
                onPressed: () => _removeUnused(context),
              ),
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
  }

  Future<void> _removeUnused(BuildContext context) async {
    final store = Money.read(context);
    final unused = store.unusedCategories.toList();
    final go = await confirm(
      context,
      title: 'Remove unused categories?',
      body:
          '${unused.map((c) => c.name).join(', ')}.\n\nNo transaction uses them. '
          'You can make any of them again.',
      action: 'Remove',
    );
    if (go) unused.forEach(store.deleteCategory);
  }

  Widget _list(BuildContext context, bool income) {
    final store = Money.of(context);
    final all = store.categories
        .where((c) => c.income == income && c.parentId == null)
        .toList();
    // "Other" stays last, so it has no handle.
    final movable = all.where((c) => !c.isFallback).toList();

    Widget tile(Category c, {Widget? trailing}) => ListTile(
      contentPadding: EdgeInsets.only(
        left: c.parentId == null ? 16 : 44,
        right: 8,
      ),
      leading: IconBubble(
        categoryIcon(c),
        size: c.parentId == null ? 42 : 34,
        color: categoryColor(context, c),
      ),
      title: Text(c.name),
      trailing: trailing,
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
          Column(
            key: ValueKey(c.id),
            children: [
              tile(
                c,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Add a subcategory to ${c.name}',
                      icon: const Icon(Icons.add),
                      onPressed: () =>
                          editCategory(context, income: income, parentId: c.id),
                    ),
                    ReorderableDragStartListener(
                      index: i,
                      child: const Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(
                          Icons.drag_handle,
                          semanticLabel: 'Drag to move',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (final part in store.partsOf(c.id)) tile(part),
            ],
          ),
      ],
    );
  }
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({this.existing, required this.income, this.parentId});

  final Category? existing;
  final bool income;
  final String? parentId;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late String? _parent = widget.parentId;
  late final Category? _model =
      widget.existing ?? Money.read(context).category(_parent);
  late String _icon = _model?.icon ?? 'other';
  late String? _color = _model?.color;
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
          c.parentId == _parent &&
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
        parentId: _parent,
      ),
    );
    Navigator.pop(context, id);
  }

  Future<void> _delete() async {
    final c = widget.existing!;
    if (await confirm(
          context,
          title: 'Delete ${c.name}?',
          body: switch (Money.read(context)) {
            final store when c.parentId != null =>
              'Its transactions move to ${store.category(c.parentId)?.name}. '
                  'Its budget is removed.',
            final store when store.partsOf(c.id).isNotEmpty =>
              'Its subcategories are deleted too. All their transactions move '
                  'to Other, and their budgets are removed.',
            _ => 'Its transactions move to Other. Its budget is removed.',
          },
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
    final store = Money.of(context);
    final homes = [
      if (c == null || !c.isFallback && store.partsOf(c.id).isEmpty)
        for (final home in store.categories)
          if (home.income == widget.income &&
              home.parentId == null &&
              !home.isFallback &&
              home.id != c?.id)
            home,
    ];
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
                    c != null
                        ? 'Edit category'
                        : _parent == null
                        ? 'New category'
                        : 'New subcategory',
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
            // One with parts of its own can't go inside another.
            if (homes.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String?>(
                initialValue: _parent,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Part of'),
                items: [
                  const DropdownMenuItem(
                    child: Text('Nothing, it’s on its own'),
                  ),
                  for (final h in homes)
                    DropdownMenuItem(value: h.id, child: Text(h.name)),
                ],
                onChanged: (id) => setState(() => _parent = id),
              ),
            ],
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
