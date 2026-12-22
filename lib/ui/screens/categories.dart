import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';

class Categories extends StatelessWidget {
  const Categories({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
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
          for (final income in [false, true]) ...[
            SectionTitle(
              income ? 'Income' : 'Expenses',
              action: 'Add',
              onAction: () => _edit(context, null, income),
            ),
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final c in store.categories.where(
                    (c) => c.income == income,
                  ))
                    ListTile(
                      leading: IconBubble(categoryIcon(c)),
                      title: Text(c.name),
                      onTap: () => _edit(context, c, income),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _edit(BuildContext context, Category? c, bool income) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _CategorySheet(existing: c, income: income),
      );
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
    store.saveCategory(
      Category(
        id: widget.existing?.id ?? newId(),
        name: name,
        income: widget.income,
        icon: _icon,
      ),
    );
    Navigator.pop(context);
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
            const SizedBox(height: 20),
            ActionButton(label: 'Save', onPressed: _save),
          ],
        ),
      ),
    );
  }
}
