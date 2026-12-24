import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../data/report.dart';
import '../../data/store.dart';
import '../widgets/common.dart';
import 'reports.dart';

class ReportForm extends StatefulWidget {
  const ReportForm({super.key, this.existing});

  final ReportSpec? existing;

  @override
  State<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<ReportForm> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late bool _income = widget.existing?.income ?? false;
  late ReportRange _range = widget.existing?.range ?? ReportRange.thisMonth;
  late DateTime? _from = widget.existing?.from;
  late DateTime? _to = widget.existing?.to;
  late ReportGroup _group = widget.existing?.group ?? ReportGroup.category;
  late final Set<String> _accounts = {...?widget.existing?.accounts};
  late final Set<String> _categories = {...?widget.existing?.categories};
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pickRange(ReportRange range) async {
    if (range != ReportRange.custom) return setState(() => _range = range);
    final today = Money.read(context).today;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: today,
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

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Give your report a name');
      return;
    }
    final custom = _range == ReportRange.custom;
    final spec = ReportSpec(
      id: widget.existing?.id ?? newId(),
      name: _name.text.trim(),
      income: _income,
      range: _range,
      from: custom ? _from : null,
      to: custom ? _to : null,
      group: _group,
      accounts: _accounts,
      categories: _categories,
    );
    Money.read(context).saveReport(spec);
    if (widget.existing != null) {
      Navigator.pop(context);
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => ReportView(spec.id)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);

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

    void toggle(Set<String> set, String id) =>
        setState(() => set.contains(id) ? set.remove(id) : set.add(id));

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New report' : 'Change report'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 50,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: 'Report name',
                      errorText: _error,
                      counterText: '',
                    ),
                    onChanged: (_) {
                      if (_error != null) setState(() => _error = null);
                    },
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Spending')),
                      ButtonSegment(value: true, label: Text('Income')),
                    ],
                    selected: {_income},
                    onSelectionChanged: (s) => setState(() {
                      _income = s.first;
                      _categories.clear();
                    }),
                  ),
                  const SectionTitle('Dates'),
                  choices(
                    ReportRange.values,
                    (r) =>
                        r == ReportRange.custom && _from != null && _to != null
                        ? '${Period(_from!, _to!)}'
                        : r.label,
                    (r) => r == _range,
                    _pickRange,
                  ),
                  const SectionTitle('Group by'),
                  choices(
                    ReportGroup.values,
                    (g) => g.label,
                    (g) => g == _group,
                    (g) => setState(() => _group = g),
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
                    (a) => toggle(_accounts, a.id),
                  ),
                  SectionTitle(
                    _categories.isEmpty
                        ? 'All categories'
                        : 'Only these categories',
                    action: _categories.isEmpty ? null : 'Use all',
                    onAction: () => setState(_categories.clear),
                  ),
                  choices(
                    store.categories.where((c) => c.income == _income),
                    (c) => store.categoryName(c.id),
                    (c) => _categories.contains(c.id),
                    (c) => toggle(_categories, c.id),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: ActionButton(
                label: widget.existing == null ? 'Create report' : 'Save',
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
