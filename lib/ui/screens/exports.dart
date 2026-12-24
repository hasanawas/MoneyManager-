import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/photo.dart';
import '../../data/export.dart';
import '../../data/export_files.dart';
import '../../data/models.dart';
import '../../data/report.dart';
import '../../data/store.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'backup_actions.dart';

/// The person's own file layouts.
class Exports extends StatelessWidget {
  const Exports({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final quiet = TextStyle(color: context.shades.quiet);
    return Scaffold(
      appBar: AppBar(title: const Text('Export files')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.shades.accent.strong,
        foregroundColor: Brand.midnight,
        shape: const StadiumBorder(),
        onPressed: () => open<void>(context, const ExportForm()),
        icon: const Icon(Icons.add),
        label: const Text('New layout'),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          104 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'Open a layout to change it or make the file. It’s remembered for '
            'next time.',
            style: quiet,
          ),
          const SizedBox(height: 16),
          if (store.exports.isEmpty)
            const Panel(
              child: EmptyState(
                icon: Icons.ios_share,
                title: 'Lay out your own file',
                body: 'Choose the columns, dates, accounts and colors.',
              ),
            )
          else
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  for (final (i, e) in store.exports.indexed) ...[
                    if (i > 0) const Divider(indent: 70),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      leading: IconBubble(_formatIcon(e.format)),
                      title: Text(e.name),
                      subtitle: Text(
                        '${e.format.label}, ${_rangeLabel(e.range, e.from, e.to).toLowerCase()}',
                        style: quiet,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => open<void>(context, ExportForm(existing: e)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

IconData _formatIcon(ExportFormat f) => switch (f) {
  ExportFormat.pdf => Icons.picture_as_pdf_outlined,
  ExportFormat.excel => Icons.table_chart_outlined,
  ExportFormat.word => Icons.description_outlined,
  ExportFormat.csv => Icons.notes,
};

String _rangeLabel(ReportRange range, DateTime? from, DateTime? to) =>
    range == ReportRange.custom && from != null && to != null
    ? '${Period(from, to)}'
    : range.label;

class ExportForm extends StatefulWidget {
  const ExportForm({super.key, this.existing});

  final ExportSpec? existing;

  @override
  State<ExportForm> createState() => _ExportFormState();
}

class _ExportFormState extends State<ExportForm> {
  late final ExportSpec _start =
      widget.existing ?? ExportSpec(id: newId(), name: '');
  late final _name = TextEditingController(text: _start.name);
  late final _heading = TextEditingController(text: _start.heading);
  late ExportFormat _format = _start.format;
  late ReportRange _range = _start.range;
  late DateTime? _from = _start.from;
  late DateTime? _to = _start.to;
  late final Set<TxKind> _kinds = {..._start.kinds};
  late final Set<String> _accounts = {..._start.accounts};
  late final Set<String> _categories = {..._start.categories};
  late List<ExportColumn> _columns = _start.columns;
  late Map<ExportColumn, String> _labels = _start.labels;
  late ReportGroup? _group = _start.group;
  late bool _oldestFirst = _start.oldestFirst;
  late bool _totals = _start.totals;
  late String _logo = _start.logo;
  late int _color = _start.color;
  late String _dates = _start.dates;
  late bool _letter = _start.letter;
  late bool _landscape = _start.landscape;
  final _scroll = ScrollController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _heading.dispose();
    _scroll.dispose();
    super.dispose();
  }

  ExportSpec get _spec {
    final custom = _range == ReportRange.custom;
    return ExportSpec(
      id: _start.id,
      name: _name.text.trim(),
      format: _format,
      range: _range,
      from: custom ? _from : null,
      to: custom ? _to : null,
      kinds: _kinds,
      accounts: _accounts,
      categories: _categories,
      columns: _columns,
      labels: _labels,
      group: _group,
      oldestFirst: _oldestFirst,
      totals: _totals,
      heading: _heading.text.trim(),
      logo: _logo,
      color: _color,
      dates: _dates,
      letter: _letter,
      landscape: _landscape,
    );
  }

  bool _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give your file a name');
      _scroll.jumpTo(0);
      return false;
    }
    Money.read(context).saveExport(_spec);
    return true;
  }

  Future<void> _share() async {
    if (!_save()) return;
    final spec = _spec;
    final data = buildExport(Money.read(context), spec);
    await shareReport(
      context,
      '${fileName(spec.name)}.${spec.format.extension}',
      () => makeExport(data),
      spec.format.mime,
    );
  }

  Future<void> _pickRange(ReportRange range) async {
    if (range != ReportRange.custom) return setState(() => _range = range);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: Money.read(context).today,
      initialDateRange: _from == null || _to == null
          ? null
          : DateTimeRange(start: _from!, end: _to!),
    );
    if (picked == null) return;
    setState(() {
      _range = range;
      _from = dayOf(picked.start);
      _to = dayOf(picked.end);
    });
  }

  Future<void> _pickLogo() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;
      final logo = base64Encode(await smallLogo(await file.readAsBytes()));
      if (mounted) setState(() => _logo = logo);
    } catch (_) {
      if (mounted) notify(context, 'We couldn’t open that picture.');
    }
  }

  Future<void> _pickColumns() async {
    await open<void>(
      context,
      _Columns(
        shown: _columns,
        labels: _labels,
        onChanged: (columns, labels) => setState(() {
          _columns = columns;
          _labels = labels;
        }),
      ),
    );
  }

  void _toggle<T>(Set<T> set, T value) =>
      setState(() => set.contains(value) ? set.remove(value) : set.add(value));

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final quiet = TextStyle(color: context.shades.quiet);
    final rowsOnly = _format == ExportFormat.csv;
    final count = buildExport(store, _spec).count;
    final categories = store.categories.where(
      (c) => _kinds.contains(c.income ? TxKind.income : TxKind.expense),
    );

    Widget choices<T>(
      Iterable<T> values,
      String Function(T) label,
      bool Function(T) selected,
      void Function(T) onTap,
    ) => Wrap(
      spacing: 8,
      children: [
        for (final v in values)
          ChoiceChip(
            showCheckmark: false,
            label: Text(label(v)),
            selected: selected(v),
            onSelected: (_) => onTap(v),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New layout' : 'File layout'),
        actions: [
          IconButton(
            tooltip: 'Save without sharing',
            icon: const Icon(Icons.check),
            onPressed: () {
              if (!_save()) return;
              Navigator.pop(context);
              notify(context, 'Saved');
            },
          ),
          if (widget.existing != null)
            PopupMenuButton<VoidCallback>(
              tooltip: 'More',
              onSelected: (run) => run(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: () {
                    if (!_save()) return;
                    store.saveExport(
                      _spec.copyWith(
                        id: newId(),
                        name: '${_name.text.trim()} copy',
                      ),
                    );
                    Navigator.pop(context);
                    notify(context, 'Copy made');
                  },
                  child: const Text('Make a copy'),
                ),
                PopupMenuItem(
                  value: () {
                    Navigator.pop(context);
                    store.deleteExport(_start.id);
                    notify(
                      context,
                      'Layout deleted',
                      undo: () => store.saveExport(_start),
                    );
                  },
                  child: const Text('Delete layout'),
                ),
              ],
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'File name and title',
                      errorText: _error,
                      counterText: '',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SectionTitle('File type'),
                  choices(
                    ExportFormat.values,
                    (f) => f.label,
                    (f) => f == _format,
                    (f) => setState(() => _format = f),
                  ),
                  if (rowsOnly)
                    Text(
                      'CSV holds only the columns and rows, for use in other '
                      'programs.',
                      style: quiet,
                    ),
                  const SectionTitle('Dates'),
                  choices(
                    ReportRange.values,
                    (r) => _rangeLabel(r, _from, _to),
                    (r) => r == _range,
                    _pickRange,
                  ),
                  const SectionTitle('Columns'),
                  Panel(
                    onTap: _pickColumns,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _columns
                                .map((c) => _labels[c] ?? c.label)
                                .join(', '),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Icon(Icons.tune, semanticLabel: 'Choose columns'),
                      ],
                    ),
                  ),
                  const SectionTitle('Include'),
                  choices(
                    TxKind.values,
                    (k) => k.label,
                    _kinds.contains,
                    (k) => _toggle(_kinds, k),
                  ),
                  SectionTitle(
                    _accounts.isEmpty ? 'All accounts' : 'Only these accounts',
                    action: _accounts.isEmpty ? null : 'Use all',
                    onAction: () => setState(_accounts.clear),
                  ),
                  choices(
                    store.accounts,
                    accountTitle,
                    (a) => _accounts.contains(a.id),
                    (a) => _toggle(_accounts, a.id),
                  ),
                  SectionTitle(
                    _categories.isEmpty
                        ? 'All categories'
                        : 'Only these categories',
                    action: _categories.isEmpty ? null : 'Use all',
                    onAction: () => setState(_categories.clear),
                  ),
                  choices(
                    categories,
                    (c) => c.id == Category.otherIncome
                        ? '${c.name} income'
                        : store.categoryName(c.id),
                    (c) => _categories.contains(c.id),
                    (c) => _toggle(_categories, c.id),
                  ),
                  const SectionTitle('Order'),
                  choices(
                    const [true, false],
                    (oldest) => oldest ? 'Oldest first' : 'Newest first',
                    (oldest) => oldest == _oldestFirst,
                    (oldest) => setState(() => _oldestFirst = oldest),
                  ),
                  const SectionTitle('Date style'),
                  choices(
                    exportDates,
                    (pattern) => ExportData(
                      store,
                      ExportSpec(id: '', name: '', dates: pattern),
                      store.month(),
                      const [],
                    ).day(store.today),
                    (pattern) => pattern == _dates,
                    (pattern) => setState(() => _dates = pattern),
                  ),
                  if (!rowsOnly) ...[
                    const SectionTitle('Group by'),
                    choices(
                      <ReportGroup?>[null, ...ReportGroup.values],
                      (g) => g?.label ?? 'No groups',
                      (g) => g == _group,
                      (g) => setState(() => _group = g),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show totals'),
                      subtitle: const Text(
                        'Income less spending. Transfers aren’t counted.',
                      ),
                      value: _totals,
                      onChanged: (on) => setState(() => _totals = on),
                    ),
                    const SectionTitle('Look'),
                    TextField(
                      controller: _heading,
                      maxLength: 60,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Your or your business’s name (optional)',
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 4,
                      children: [
                        for (final MapEntry(:key, :value)
                            in exportColors.entries)
                          Semantics(
                            button: true,
                            selected: value == _color,
                            label: '$key color',
                            child: InkResponse(
                              onTap: () => setState(() => _color = value),
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: CircleAvatar(
                                  radius: 18,
                                  backgroundColor: Color(value),
                                  child: value == _color
                                      ? const Icon(
                                          Icons.check,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (_format.paged) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (_logo.isNotEmpty) ...[
                          Container(
                            height: 56,
                            constraints: const BoxConstraints(maxWidth: 120),
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              // Files are white, whatever the app's theme.
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: context.shades.line),
                            ),
                            child: Image.memory(
                              base64Decode(_logo),
                              gaplessPlayback: true,
                              semanticLabel: 'Your logo',
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        TextButton(
                          onPressed: _pickLogo,
                          child: Text(
                            _logo.isEmpty ? 'Add a logo' : 'Change logo',
                          ),
                        ),
                        if (_logo.isNotEmpty)
                          TextButton(
                            onPressed: () => setState(() => _logo = ''),
                            child: const Text('Remove'),
                          ),
                      ],
                    ),
                    const SectionTitle('Paper'),
                    choices(
                      const [false, true],
                      (letter) => letter ? 'US Letter' : 'A4',
                      (letter) => letter == _letter,
                      (letter) => setState(() => _letter = letter),
                    ),
                    choices(
                      const [false, true],
                      (wide) => wide ? 'Wide' : 'Tall',
                      (wide) => wide == _landscape,
                      (wide) => setState(() => _landscape = wide),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                children: [
                  Text(
                    switch (count) {
                      0 => 'No transactions match these choices.',
                      1 =>
                        '1 transaction. Anyone who gets the file can read it.',
                      _ =>
                        '$count transactions. Anyone who gets the file can read them.',
                    },
                    textAlign: TextAlign.center,
                    style: quiet,
                  ),
                  const SizedBox(height: 8),
                  ActionButton(
                    label: 'Share ${_format.label} file',
                    onPressed: count == 0 ? null : _share,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Which columns a file has, in what order and under what names.
class _Columns extends StatefulWidget {
  const _Columns({
    required this.shown,
    required this.labels,
    required this.onChanged,
  });

  final List<ExportColumn> shown;
  final Map<ExportColumn, String> labels;
  final void Function(List<ExportColumn>, Map<ExportColumn, String>) onChanged;

  @override
  State<_Columns> createState() => _ColumnsState();
}

class _ColumnsState extends State<_Columns> {
  late final Set<ExportColumn> _on = {...widget.shown};
  late final List<ExportColumn> _order = {
    ...widget.shown,
    ...ExportColumn.values,
  }.toList();
  late final Map<ExportColumn, String> _labels = {...widget.labels};

  void _changed() => widget.onChanged(
    [
      for (final c in _order)
        if (_on.contains(c)) c,
    ],
    {..._labels},
  );

  Future<void> _rename(ExportColumn c) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _Rename(c, _labels[c] ?? c.label),
    );
    if (name == null) return;
    setState(() {
      if (name.isEmpty || name == c.label) {
        _labels.remove(c);
      } else {
        _labels[c] = name;
      }
    });
    _changed();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Columns')),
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
          'Switch columns on or off, drag them into order, and tap the pencil to '
          'rename one.',
          style: TextStyle(color: context.shades.quiet),
        ),
      ),
      onReorderItem: (from, to) {
        setState(() => _order.insert(to, _order.removeAt(from)));
        _changed();
      },
      children: [
        for (final (i, c) in _order.indexed)
          Padding(
            key: ValueKey(c),
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Row(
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
                  Expanded(
                    child: Text(
                      _labels[c] ?? c.label,
                      style: context.text.bodyLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rename ${_labels[c] ?? c.label}',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => _rename(c),
                  ),
                  MergeSemantics(
                    child: Semantics(
                      label: 'Show ${_labels[c] ?? c.label}',
                      child: Switch(
                        value: _on.contains(c),
                        // A file needs at least one column.
                        onChanged: _on.length == 1 && _on.contains(c)
                            ? null
                            : (on) {
                                setState(() => on ? _on.add(c) : _on.remove(c));
                                _changed();
                              },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}

class _Rename extends StatefulWidget {
  const _Rename(this.column, this.name);

  final ExportColumn column;
  final String name;

  @override
  State<_Rename> createState() => _RenameState();
}

class _RenameState extends State<_Rename> {
  late final _text = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, _text.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Name for ${widget.column.label}'),
    content: TextField(
      controller: _text,
      autofocus: true,
      maxLength: 30,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(
        labelText: 'Column name',
        helperText: 'Leave empty to use ${widget.column.label}',
        counterText: '',
      ),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _done, child: const Text('Rename')),
    ],
  );
}
