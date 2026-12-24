import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/import_file.dart';
import '../../data/models.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'backup_actions.dart';

/// Picks a file, reads it, and shows what's in it before anything is saved.
Future<void> importFile(BuildContext context, {Account? account}) async {
  if (Money.read(context).activeAccounts.isEmpty) {
    return notify(context, 'First add the account this file is for.');
  }
  final List<List<String>> rows;
  try {
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;
    rows = await busy(
      context,
      'Reading your file',
      () async => compute(readTable, await file.readAsBytes()),
    );
  } catch (e) {
    if (context.mounted) {
      notify(
        context,
        e is FormatException && e.message.contains('.xlsx')
            ? e.message
            : 'We couldn’t read that. Pick an Excel (.xlsx) or CSV file.',
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (rows.isEmpty) return notify(context, 'That file is empty.');
  await open<void>(context, ImportPage(rows, account: account));
}

class ImportPage extends StatefulWidget {
  const ImportPage(this.rows, {super.key, this.account});

  final List<List<String>> rows;
  final Account? account;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  late ImportPlan _plan = guessPlan(widget.rows);
  late Account _account =
      widget.account ?? Money.read(context).lastUsedAccount!;
  List<ImportRow> _rows = [];
  final _chosen = <int>{};

  @override
  void initState() {
    super.initState();
    _read();
  }

  void _read() {
    _rows = _plan.ready
        ? buildImport(Money.read(context), widget.rows, _plan, _account)
        : const [];
    _chosen
      ..clear()
      ..addAll([
        for (final r in _rows)
          if (r.tx != null && !r.duplicate) r.line,
      ]);
  }

  void _use(ImportPlan plan) => setState(() {
    _plan = plan;
    _read();
  });

  int get _width => widget.rows.fold(0, (w, r) => r.length > w ? r.length : w);

  /// A column's name in the file, or its letter and first value.
  String _columnName(int i) {
    String at(int row) {
      final r = widget.rows.elementAtOrNull(row);
      return r == null || i >= r.length ? '' : r[i].trim();
    }

    final name = _plan.header < 0 ? '' : at(_plan.header);
    final example = at(_plan.header + 1);
    return name.isEmpty
        ? 'Column ${i + 1}${example.isEmpty ? '' : ': $example'}'
        : name;
  }

  Future<void> _pickColumn(ImportColumn c) async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .75,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('${c.label} is in', style: context.text.titleLarge),
              ),
              for (var i = -1; i < _width; i++)
                ListTile(
                  title: Text(
                    i < 0 ? 'Not in this file' : _columnName(i),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: (_plan.columns[c] ?? -1) == i
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    _use(
      _plan.copyWith(
        columns: {
          for (final e in _plan.columns.entries)
            if (e.key != c && e.value != picked) e.key: e.value,
          if (picked >= 0) c: picked,
        },
      ),
    );
  }

  void _save() {
    final store = Money.read(context);
    final (txs, categories) = finishImport([
      for (final r in _rows)
        if (_chosen.contains(r.line)) r,
    ]);
    store.addAll(txs, categories);
    Navigator.pop(context);
    notify(
      context,
      '${txs.length} ${txs.length == 1 ? 'transaction' : 'transactions'} added',
      undo: () => store.removeAll(txs, categories),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    final quiet = TextStyle(color: context.shades.quiet);
    final chosen = [
      for (final r in _rows)
        if (_chosen.contains(r.line)) r.tx!,
    ];
    final change = chosen.fold(
      0,
      (sum, t) => sum + (t.kind == TxKind.income ? t.amount : -t.amount),
    );
    final twins = _rows.where((r) => r.duplicate).length;
    final skipped = _rows.where((r) => r.problem != null).length;
    final columns = _plan.columns;
    const gap = SizedBox(height: 12);

    final top = <Widget>[
      PickerField(
        label: 'Add them to',
        value: accountTitle(_account),
        onTap: () async {
          final a = await pickAccount(
            context,
            title: 'Which account is this file for?',
            where: (_) => true,
          );
          if (a != null) {
            setState(() {
              _account = a;
              _read();
            });
          }
        },
      ),
      const SectionTitle('What’s in each column'),
      for (final c in ImportColumn.values) ...[
        PickerField(
          label: c.label,
          value: columns[c] == null ? null : _columnName(columns[c]!),
          onTap: () => _pickColumn(c),
        ),
        gap,
      ],
      const SizedBox(height: 4),
      Text('Dates are written', style: quiet),
      const SizedBox(height: 4),
      Wrap(
        spacing: 8,
        children: [
          for (final o in DateOrder.values)
            ChoiceChip(
              label: Text(o.label),
              selected: _plan.dates == o,
              onSelected: (_) => _use(_plan.copyWith(dates: o)),
            ),
        ],
      ),
      if (columns.containsKey(ImportColumn.amount)) ...[
        gap,
        Text('Amounts without a minus sign are', style: quiet),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final (out, label) in const [
              (true, 'Money spent'),
              (false, 'Money received'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: _plan.plusIsOut == out,
                onSelected: (_) => _use(_plan.copyWith(plusIsOut: out)),
              ),
          ],
        ),
      ],
      const SectionTitle('Check before saving'),
      Text(
        !_plan.ready
            ? 'Choose the columns with the date and the amount.'
            : [
                '${chosen.length} of ${_rows.length} rows will be added.',
                if (twins > 0)
                  '$twins look like ones you already have, so they’re left out. '
                      'Tick them to add them anyway.',
                if (skipped > 0) '$skipped can’t be read.',
              ].join(' '),
      ),
      if (chosen.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          '${(store.account(_account.linkedAccountId) ?? _account).name} goes '
          'from ${moneyText(context, store.balance(_account))} to '
          '${moneyText(context, store.balance(_account) + change)}.',
          style: quiet,
        ),
      ],
      const SizedBox(height: 8),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Import transactions')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                itemCount: top.length + _rows.length,
                itemBuilder: (context, i) => i < top.length
                    ? top[i]
                    : _tile(context, _rows[i - top.length]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: ActionButton(
                label: chosen.isEmpty ? 'Add' : 'Add ${chosen.length}',
                onPressed: chosen.isEmpty ? null : _save,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, ImportRow r) {
    final store = Money.of(context);
    final quiet = TextStyle(color: context.shades.quiet);
    final t = r.tx;
    if (t == null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const SizedBox(width: 48, child: Icon(Icons.block)),
        title: Text('Row ${r.line}: ${r.problem!.toLowerCase()}', style: quiet),
        subtitle: Text(
          widget.rows[r.line - 1].where((c) => c.isNotEmpty).join(', '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: quiet,
        ),
      );
    }
    final category = r.newCategory == null
        ? store.categoryName(t.categoryId)
        : '${r.newCategory} (new)';
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: _chosen.contains(r.line),
      onChanged: (on) =>
          setState(() => on! ? _chosen.add(r.line) : _chosen.remove(r.line)),
      title: Text(
        t.payee.isEmpty ? category : t.payee,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          longDay(t.date),
          if (r.duplicate)
            'already here?'
          else if (t.payee.isNotEmpty)
            category,
        ].join(', '),
        style: r.duplicate ? TextStyle(color: context.shades.warn) : quiet,
      ),
      secondary: Amount(
        t.kind == TxKind.income ? t.amount : -t.amount,
        plus: true,
        style: context.text.titleSmall,
      ),
    );
  }
}
