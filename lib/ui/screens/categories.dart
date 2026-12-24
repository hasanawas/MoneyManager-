import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'statistics.dart';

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
            'Open one to add subcategories inside it, see what each took, or '
            'change it. Drag to reorder.',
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
      onTap: () => c.parentId == null && !c.isFallback
          ? open<void>(context, CategoryPage(c.id))
          : editCategory(context, existing: c, income: income),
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

/// Inside one category: its subcategories, what each took in a month, and the
/// only place to make new ones.
class CategoryPage extends StatefulWidget {
  const CategoryPage(this.id, {super.key});

  final String id;

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  /// Months before the current one.
  int _back = 0;

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final c = store.category(widget.id);
    // Gone while this page slides away.
    if (c == null) return const Scaffold();
    final month = store.month(_back);
    final kind = c.income ? TxKind.income : TxKind.expense;
    final sums = <String, int>{};
    for (final t in store.transactions) {
      if (t.kind != kind || !month.contains(t.date)) continue;
      final id = t.categoryId;
      if (id == c.id || store.parents[id] == c.id) {
        sums[id!] = (sums[id] ?? 0) + t.amount;
      }
    }
    final total = sums.values.fold(0, (a, b) => a + b);
    final parts = store.partsOf(c.id).toList();
    final loose = sums[c.id] ?? 0;
    final quiet = TextStyle(color: context.shades.quiet);

    void statistics(String id) => open<void>(
      context,
      CategoryStatistics(
        id,
        income: c.income,
        period: month,
        title: monthLabel(month),
      ),
    );

    Widget share(int amount) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Meter(
        total == 0 ? 0 : amount / total,
        height: 6,
        color: c.income ? null : context.shades.moneyOut,
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(c.name),
        actions: [
          IconButton(
            tooltip: 'Edit category',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              await editCategory(context, existing: c, income: c.income);
              if (context.mounted && store.category(c.id) == null) {
                Navigator.pop(context);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Earlier month',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _back++),
              ),
              Expanded(
                child: Text(
                  monthLabel(month),
                  textAlign: TextAlign.center,
                  style: context.text.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Later month',
                icon: const Icon(Icons.chevron_right),
                onPressed: _back == 0 ? null : () => setState(() => _back--),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Panel(
            onTap: () => statistics(c.id),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.income
                            ? 'Received from ${c.name}'
                            : 'Spent on ${c.name}',
                        style: quiet,
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Amount(total, style: context.text.displaySmall),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
          ),
          const SectionTitle('Subcategories'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                if (parts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'None yet. Split ${c.name} into parts to see what each '
                      'one takes.',
                      style: quiet,
                    ),
                  ),
                for (final p in parts)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 14, right: 4),
                    leading: IconBubble(
                      categoryIcon(p),
                      color: categoryColor(context, p),
                    ),
                    title: Row(
                      children: [
                        Expanded(child: Text(p.name)),
                        const SizedBox(width: 8),
                        Amount(sums[p.id] ?? 0, style: context.text.titleSmall),
                      ],
                    ),
                    subtitle: share(sums[p.id] ?? 0),
                    trailing: IconButton(
                      tooltip: 'Edit ${p.name}',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () =>
                          editCategory(context, existing: p, income: p.income),
                    ),
                    onTap: () => statistics(p.id),
                  ),
                if (parts.isNotEmpty && loose > 0)
                  ListTile(
                    contentPadding: const EdgeInsets.only(left: 14, right: 68),
                    leading: IconBubble(categoryIcon(c)),
                    title: Row(
                      children: [
                        const Expanded(child: Text('No subcategory')),
                        const SizedBox(width: 8),
                        Amount(loose, style: context.text.titleSmall),
                      ],
                    ),
                    subtitle: share(loose),
                  ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  leading: const IconBubble(Icons.add),
                  title: const Text('Add subcategory'),
                  onTap: () =>
                      editCategory(context, income: c.income, parentId: c.id),
                ),
              ],
            ),
          ),
        ],
      ),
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
      if (c?.parentId != null)
        for (final home in store.categories)
          if (home.income == widget.income &&
              home.parentId == null &&
              !home.isFallback)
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
                        ? c.parentId == null
                              ? 'Edit category'
                              : 'Edit subcategory'
                        : _parent == null
                        ? 'New category'
                        : 'New subcategory in ${store.category(_parent)?.name}',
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
            // Only a subcategory can move, and only into another category.
            if (homes.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _parent,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Inside'),
                items: [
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
