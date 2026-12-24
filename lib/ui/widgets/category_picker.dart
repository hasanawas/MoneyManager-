import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../data/store.dart';
import '../screens/categories.dart';
import '../theme.dart';
import 'common.dart';

/// Lets a person type any category, or pick one of their own. Gives its id.
Future<String?> pickCategory(BuildContext context, {required bool income}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CategoryPicker(income),
    );

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker(this.income);

  final bool income;

  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// The category a new subcategory is being typed for.
  Category? _inside;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _make(String name) {
    final id = newId();
    Money.read(context).saveCategory(
      Category(
        id: id,
        name: name,
        income: widget.income,
        icon: _inside?.icon ?? 'other',
        color: _inside?.color,
        parentId: _inside?.id,
      ),
    );
    Navigator.pop(context, id);
  }

  void _goInside(Category? c, {bool typing = false}) {
    setState(() {
      _inside = c;
      _text.clear();
    });
    if (typing) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final typed = _text.text.trim();
    final query = typed.toLowerCase();
    final mine = store.categories.where((c) => c.income == widget.income);
    final options = [
      for (final c in mine)
        // Parts are found inside their category, or by searching.
        if ((_inside == null
                ? c.parentId == null || query.isNotEmpty
                : c.parentId == _inside!.id) &&
            store.categoryName(c.id).toLowerCase().contains(query))
          c,
    ];
    final exists = mine.any(
      (c) => c.parentId == _inside?.id && c.name.toLowerCase() == query,
    );

    Widget tile(Category c) {
      final parts = store.partsOf(c.id);
      // Straight inside, unless there's nothing there to choose from.
      final opens = _inside == null && parts.isNotEmpty;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: IconBubble(categoryIcon(c), color: categoryColor(context, c)),
        title: Text(_inside == null ? store.categoryName(c.id) : c.name),
        subtitle: c.isFallback
            ? const Text('For anything without a category')
            : opens
            ? Text(
                parts.map((p) => p.name).join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              )
            : null,
        trailing: opens
            ? const Padding(
                padding: EdgeInsets.all(12),
                child: Icon(Icons.chevron_right),
              )
            : c.parentId == null && !c.isFallback
            ? IconButton(
                tooltip: 'Add a subcategory in ${c.name}',
                icon: const Icon(Icons.add),
                onPressed: () => _goInside(c, typing: true),
              )
            : null,
        onTap: () => opens ? _goInside(c) : Navigator.pop(context, c.id),
      );
    }

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .75,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (_inside != null)
                    IconButton(
                      tooltip: 'Back to all categories',
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => _goInside(null),
                    ),
                  Expanded(
                    child: Text(
                      _inside == null ? 'Category' : _inside!.name,
                      style: context.text.titleLarge,
                    ),
                  ),
                  if (_inside == null)
                    TextButton(
                      onPressed: () => open<void>(context, const Categories()),
                      child: const Text('Edit'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _text,
                focusNode: _focus,
                maxLength: 30,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: _inside == null
                      ? 'Type your own, or search'
                      : 'New subcategory in ${_inside!.name}',
                  counterText: '',
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) {
                  if (typed.isEmpty) return;
                  if (!exists) return _make(typed);
                  Navigator.pop(
                    context,
                    mine
                        .firstWhere(
                          (c) =>
                              c.parentId == _inside?.id &&
                              c.name.toLowerCase() == query,
                        )
                        .id,
                  );
                },
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    if (typed.isNotEmpty && !exists)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const IconBubble(Icons.add),
                        title: Text('Make “$typed”'),
                        subtitle: _inside == null
                            ? null
                            : Text('In ${_inside!.name}'),
                        onTap: () => _make(typed),
                      ),
                    if (typed.isEmpty && _inside == null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const IconBubble(Icons.add),
                        title: const Text('New category'),
                        subtitle: const Text('Choose its name, icon and color'),
                        onTap: () async {
                          final id = await editCategory(
                            context,
                            income: widget.income,
                          );
                          if (id != null && context.mounted) {
                            Navigator.pop(context, id);
                          }
                        },
                      ),
                    if (query.isEmpty && _inside != null)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: IconBubble(
                          categoryIcon(_inside!),
                          color: categoryColor(context, _inside!),
                        ),
                        title: Text('Just ${_inside!.name}'),
                        onTap: () => Navigator.pop(context, _inside!.id),
                      ),
                    for (final c in options) tile(c),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
