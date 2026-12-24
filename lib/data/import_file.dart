import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../core/dates.dart';
import '../core/money.dart';
import 'export.dart';
import 'models.dart';
import 'store.dart';

/// Reads a CSV or Excel file into rows of text. Dates in Excel files come out
/// as `2026-12-24`.
List<List<String>> readTable(Uint8List bytes) {
  bool starts(List<int> mark) =>
      bytes.length >= mark.length &&
      [for (var i = 0; i < mark.length; i++) bytes[i] == mark[i]]
          .every((b) => b);

  if (starts([0xD0, 0xCF, 0x11, 0xE0])) {
    throw const FormatException(
      'That’s an older or locked Excel file. Save it as .xlsx or CSV without a '
      'password, then try again.',
    );
  }
  final rows = starts([0x50, 0x4B])
      ? _readExcel(bytes)
      : _readCsv(_decode(bytes));
  return [
    for (final r in rows)
      if (r.any((c) => c.trim().isNotEmpty)) r,
  ];
}

String _decode(Uint8List bytes) {
  if (bytes.length >= 2 &&
      (bytes[0] == 0xFF && bytes[1] == 0xFE ||
          bytes[0] == 0xFE && bytes[1] == 0xFF)) {
    final little = bytes[0] == 0xFF;
    return String.fromCharCodes([
      for (var i = 2; i + 1 < bytes.length; i += 2)
        little ? bytes[i] | bytes[i + 1] << 8 : bytes[i] << 8 | bytes[i + 1],
    ]);
  }
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return latin1.decode(bytes);
  }
}

List<List<String>> _readCsv(String text) {
  // The separator is the one that splits the first lines most evenly.
  final lines = const LineSplitter().convert(text).take(20).toList();
  var separator = ',';
  var best = 0;
  for (final s in [',', ';', '\t', '|']) {
    final counts = <int, int>{};
    for (final l in lines) {
      final n = s.allMatches(l.replaceAll(RegExp('"[^"]*"'), '')).length;
      if (n > 0) counts[n] = (counts[n] ?? 0) + 1;
    }
    final score = counts.values.fold(0, (a, b) => a > b ? a : b);
    if (score > best) (separator, best) = (s, score);
  }

  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (quoted) {
      if (c != '"') {
        cell.write(c);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (c == '"' && cell.isEmpty) {
      quoted = true;
    } else if (c == separator) {
      endCell();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endCell();
      rows.add(row);
      row = [];
    } else {
      cell.write(c);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    endCell();
    rows.add(row);
  }
  return rows;
}

/// More than any sheet of transactions needs. A small file can claim to
/// unpack into something that fills the phone's memory.
const _mostBytes = 100 * 1024 * 1024;

List<List<String>> _readExcel(Uint8List bytes) {
  final files = ZipDecoder().decodeBytes(bytes);
  XmlDocument? part(String name) {
    final f = files.findFile(name);
    if (f == null) return null;
    if (f.size > _mostBytes) throw const FormatException('Too large');
    return XmlDocument.parse(utf8.decode(f.readBytes()!));
  }

  Iterable<XmlElement> all(XmlNode? n, String name) =>
      n?.findAllElements(name, namespaceUri: '*') ?? const [];
  // The spelled-out reading of a word is not a part of its text.
  String textOf(XmlElement e) => all(e, 't')
      .where((t) => t.parentElement?.localName != 'rPh')
      .map((t) => t.innerText)
      .join();

  final book = part('xl/workbook.xml');
  if (book == null) throw const FormatException('Not an Excel file');
  final since1904 = all(
    book,
    'workbookPr',
  ).any((e) => const {'1', 'true'}.contains(e.getAttribute('date1904')));
  final shared = [
    for (final e in all(part('xl/sharedStrings.xml'), 'si')) textOf(e),
  ];

  // Dates are plain numbers: only the cell's style tells them apart.
  final styles = part('xl/styles.xml');
  final custom = {
    for (final f in all(styles, 'numFmt'))
      f.getAttribute('numFmtId'): f.getAttribute('formatCode') ?? '',
  };
  bool isDate(String? id) {
    final n = int.tryParse(id ?? '') ?? 0;
    if (custom[id] case final code?) {
      final bare = code.replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '');
      return RegExp('[dy]', caseSensitive: false).hasMatch(bare);
    }
    return n >= 14 && n <= 17 || n == 22;
  }

  final dated = [
    for (final group in all(styles, 'cellXfs'))
      for (final x in group.childElements) isDate(x.getAttribute('numFmtId')),
  ];

  int column(String reference) {
    var n = 0;
    for (final c in reference.codeUnits) {
      if (c < 65 || c > 90) break;
      n = n * 26 + c - 64;
    }
    return n - 1;
  }

  String read(XmlElement c) {
    if (c.getAttribute('t') == 'inlineStr') return textOf(c);
    final v = all(c, 'v').firstOrNull?.innerText ?? '';
    if (v.isEmpty) return '';
    switch (c.getAttribute('t')) {
      case 's':
        return shared[int.parse(v)];
      case 'str' || 'b' || 'e' || 'd':
        return v.length > 10 && c.getAttribute('t') == 'd'
            ? v.substring(0, 10)
            : v;
    }
    final number = double.tryParse(v);
    if (number == null) return v;
    final style = int.tryParse(c.getAttribute('s') ?? '') ?? 0;
    if (style < dated.length && dated[style] && number >= 1) {
      return isoDay(
        since1904
            ? DateTime(1904, 1, 1 + number.floor())
            : DateTime(1899, 12, 30 + number.floor()),
      );
    }
    // Excel stores 0.1 + 0.2 as 0.30000000000000004.
    return number == number.roundToDouble() && number.abs() < 1e15
        ? number.toStringAsFixed(0)
        : number.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  List<List<String>> sheet(XmlDocument doc) => [
    for (final r in all(doc, 'row'))
      () {
        final cells = <String>[];
        for (final c in all(r, 'c')) {
          final at = switch (c.getAttribute('r')) {
            final s? => column(s),
            null => cells.length,
          };
          // The widest sheet Excel allows.
          if (at < 0 || at >= 16384) continue;
          while (cells.length <= at) {
            cells.add('');
          }
          cells[at] = read(c);
        }
        return cells;
      }(),
  ];

  // The sheet with the most in it. Others tend to be covers or summaries.
  var most = <List<String>>[];
  for (final f in files.files) {
    if (!RegExp(r'^xl/worksheets/[^/]+\.xml$').hasMatch(f.name)) continue;
    final rows = sheet(part(f.name)!);
    if (rows.length > most.length) most = rows;
  }
  return most;
}

/// What a column of the file can hold.
enum ImportColumn {
  date('Date'),
  amount('Amount'),
  moneyOut('Money out'),
  moneyIn('Money in'),
  kind('In or out'),
  payee('Name'),
  category('Category'),
  note('Note');

  const ImportColumn(this.label);
  final String label;
}

enum DateOrder {
  dayFirst('Day first, 24/12/2026'),
  monthFirst('Month first, 12/24/2026'),
  yearFirst('Year first, 2026-12-24');

  const DateOrder(this.label);
  final String label;
}

/// How to read a table. The person can correct any of it.
class ImportPlan {
  const ImportPlan({
    required this.header,
    required this.columns,
    required this.dates,
    required this.plusIsOut,
  });

  /// The row with the names of the columns, or -1.
  final int header;
  final Map<ImportColumn, int> columns;
  final DateOrder dates;

  /// Whether an amount without a minus sign was spent.
  final bool plusIsOut;

  bool get ready =>
      columns.containsKey(ImportColumn.date) &&
      (columns.containsKey(ImportColumn.amount) ||
          columns.containsKey(ImportColumn.moneyOut) ||
          columns.containsKey(ImportColumn.moneyIn));

  ImportPlan copyWith({
    Map<ImportColumn, int>? columns,
    DateOrder? dates,
    bool? plusIsOut,
  }) => ImportPlan(
    header: header,
    columns: columns ?? this.columns,
    dates: dates ?? this.dates,
    plusIsOut: plusIsOut ?? this.plusIsOut,
  );
}

const _names = {
  ImportColumn.kind: ['type', 'dr/cr', 'cr/dr', 'debit/credit', 'direction'],
  ImportColumn.date: ['date', 'day', 'posted'],
  ImportColumn.moneyOut: [
    'money out', 'debit', 'withdraw', 'paid out', 'spent', 'expense', //
  ],
  ImportColumn.moneyIn: [
    'money in', 'credit', 'deposit', 'paid in', 'received', 'income', //
  ],
  ImportColumn.amount: ['amount', 'value', 'sum', 'total'],
  ImportColumn.category: ['category'],
  ImportColumn.payee: [
    'name', 'payee', 'description', 'details', 'particulars', 'merchant', //
    'narration', 'shop', 'title', 'item',
  ],
  ImportColumn.note: ['note', 'memo', 'remark', 'comment', 'reference'],
};

/// Works out as much as it can from the names and contents of the columns.
ImportPlan guessPlan(List<List<String>> rows) {
  Map<ImportColumn, int> match(List<String> row) {
    final found = <ImportColumn, int>{};
    for (final MapEntry(key: column, value: words) in _names.entries) {
      for (final word in words) {
        if (found.containsKey(column)) break;
        for (final (i, cell) in row.indexed) {
          final name = cell.trim().toLowerCase();
          // A long cell is a sentence, not a name.
          if (name.length > 40 || found.containsValue(i)) continue;
          if (RegExp('\\b${RegExp.escape(word)}').hasMatch(name)) {
            found[column] = i;
            break;
          }
        }
      }
    }
    return found;
  }

  var header = -1;
  var columns = <ImportColumn, int>{};
  for (final (i, row) in rows.take(30).indexed) {
    final found = match(row);
    if (found.length > columns.length && found.length >= 2) {
      (header, columns) = (i, found);
    }
  }
  final body = rows.skip(header + 1).take(200).toList();
  final width = body.fold(0, (w, r) => r.length > w ? r.length : w);
  List<String> cells(int i) => [
    for (final r in body)
      if (i < r.length && r[i].trim().isNotEmpty) r[i],
  ];
  bool mostly(int i, bool Function(String) test) {
    final all = cells(i);
    return all.length * 2 > body.length &&
        all.where(test).length * 10 >= all.length * 8;
  }

  bool looksLikeDate(String s) =>
      DateOrder.values.any((o) => parseAnyDate(s, o) != null);
  // Without names, the contents have to do.
  if (header < 0) {
    for (var i = 0; i < width; i++) {
      if (columns.containsValue(i)) continue;
      if (!columns.containsKey(ImportColumn.date) && mostly(i, looksLikeDate)) {
        columns[ImportColumn.date] = i;
      } else if (!columns.containsKey(ImportColumn.amount) &&
          mostly(i, (s) => parseLoose(s) != null)) {
        columns[ImportColumn.amount] = i;
      } else if (!columns.containsKey(ImportColumn.payee) &&
          mostly(i, (s) => RegExp('[^0-9 .,:/-]').hasMatch(s))) {
        columns[ImportColumn.payee] = i;
      }
    }
  }

  var dates = DateOrder.dayFirst;
  if (columns[ImportColumn.date] case final i?) {
    var best = -1;
    for (final order in DateOrder.values) {
      final n = cells(i).where((s) => parseAnyDate(s, order) != null).length;
      if (n > best) (dates, best) = (order, n);
    }
  }
  final amounts = switch (columns[ImportColumn.amount]) {
    final i? => cells(i).map(parseLoose).nonNulls,
    null => const <double>[],
  };
  return ImportPlan(
    header: header,
    columns: columns,
    dates: dates,
    plusIsOut: !amounts.any((a) => a < 0),
  );
}

const _months = [
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

/// Reads a date however a bank might write it. Null when it isn't one.
DateTime? parseAnyDate(String text, DateOrder order) {
  DateTime? made(int y, int m, int d) {
    final year = y < 100 ? 2000 + y : y;
    if (year < 1950 || year > 2200 || m < 1 || m > 12 || d < 1) return null;
    final date = DateTime(year, m, d);
    return date.month == m ? date : null;
  }

  final s = text.trim().toLowerCase();
  final whole = RegExp(r'^(20\d\d)(\d\d)(\d\d)$').firstMatch(s);
  if (whole != null) {
    return made(
      int.parse(whole[1]!),
      int.parse(whole[2]!),
      int.parse(whole[3]!),
    );
  }
  final numbers = RegExp(
    r'^(\d{1,4})[-/. ](\d{1,2})[-/. ](\d{1,4})(?:[t ,].*)?$',
  ).firstMatch(s);
  if (numbers != null) {
    final a = int.parse(numbers[1]!),
        b = int.parse(numbers[2]!),
        c = int.parse(numbers[3]!);
    // Four digits can only be a year.
    if (numbers[1]!.length == 4) return made(a, b, c);
    if (numbers[1]!.length == 3 || numbers[3]!.length == 3) return null;
    return switch (order) {
      DateOrder.dayFirst => made(c, b, a),
      DateOrder.monthFirst => made(c, a, b),
      DateOrder.yearFirst => numbers[3]!.length == 4 ? null : made(a, b, c),
    };
  }
  final word = RegExp('[a-z]{3,}')
      .allMatches(s)
      .map((m) {
        return _months.indexOf(m[0]!.substring(0, 3)) + 1;
      })
      .where((m) => m > 0);
  if (word.isEmpty) return null;
  final parts = RegExp(r'\d+').allMatches(s).map((m) => m[0]!).toList();
  if (parts.length < 2) return null;
  // `24 Dec 2026`, `Dec 24, 2026` or `2026 Dec 24`, perhaps with a time.
  return parts[0].length == 4
      ? made(int.parse(parts[0]), word.first, int.parse(parts[1]))
      : made(int.parse(parts[1]), word.first, int.parse(parts[0]));
}

/// Reads an amount with whatever currency, separators and minus sign it has.
double? parseLoose(String text) {
  var s = text.trim().toUpperCase().replaceAll('−', '-');
  if (s.isEmpty) return null;
  var negative = false;
  if (s.startsWith('(') && s.endsWith(')')) {
    negative = true;
    s = s.substring(1, s.length - 1);
  }
  if (RegExp(r'\bDR\.?$').hasMatch(s)) negative = true;
  s = s.replaceAll(RegExp(r'\b(DR|CR)\.?$'), '').trim();
  if (s.startsWith('-') || s.endsWith('-')) {
    negative = true;
  }
  // What's left may only be a currency around one number.
  final match = RegExp(
    r"^[+-]?\s*[^\d\s.,+-]{0,4}\.?\s*[+-]?\s*(\d[\d.,'\s]*|[.,]\d+)\s*[^\d\s.,+-]{0,4}\s*-?$",
  ).firstMatch(s);
  if (match == null) return null;
  if (RegExp(r'\s-\d').hasMatch(s) || RegExp(r'^[^\d]+-').hasMatch(s)) {
    negative = true;
  }
  var digits = match[1]!.replaceAll(RegExp(r"['\s]"), '');
  final comma = digits.lastIndexOf(','), dot = digits.lastIndexOf('.');
  final commas = ','.allMatches(digits).length;
  // `1.234,50` and `12,5` use the comma for cents. `1,234` doesn't.
  final commaIsPoint =
      comma > dot && (dot >= 0 || commas == 1 && digits.length - comma != 4);
  digits = commaIsPoint
      ? digits.replaceAll('.', '').replaceAll(',', '.')
      : digits.replaceAll(',', '');
  final value = double.tryParse(digits);
  return value == null
      ? null
      : negative
      ? -value
      : value;
}

/// One row of the file, as it would be saved.
class ImportRow {
  ImportRow(this.line, {this.tx, this.newCategory, this.problem});

  /// Counted from 1, as spreadsheets do. Empty rows aren't counted.
  final int line;

  /// Null when [problem] says why it can't be saved.
  final Tx? tx;

  /// A category named in the file that isn't in the app yet.
  final String? newCategory;
  final String? problem;

  /// Whether the same amount on the same day is already in the account.
  bool duplicate = false;
}

List<ImportRow> buildImport(
  MoneyStore store,
  List<List<String>> rows,
  ImportPlan plan,
  Account account,
) {
  final currency = store.currency;
  final now = DateTime.now().millisecondsSinceEpoch;
  final byName = {
    for (final c in store.categories)
      (c.income, store.categoryName(c.id).toLowerCase()): c.id,
  };
  // Each one already here explains one row, so two coffees stay two coffees.
  final present = <(DateTime, int), int>{};
  for (final t in store.transactions) {
    for (final id in {t.accountId, ?t.toAccountId}) {
      if (id != (account.linkedAccountId ?? account.id)) continue;
      final key = (t.date, t.effectOn(id));
      present[key] = (present[key] ?? 0) + 1;
    }
  }

  // Only this app's own files say so. Those rows only make sense with both
  // accounts, and counting them as income would be wrong.
  final ours =
      plan.header >= 0 &&
      rows[plan.header].contains(ExportColumn.toAccount.label);
  final neither = {
    for (final k in [TxKind.transfer, TxKind.adjustment, TxKind.loan]) k.label,
  };

  int? minor(double? v) => v == null ? null : _toMinor(currency, v);
  final result = <ImportRow>[];
  for (final (i, row) in rows.indexed.skip(plan.header + 1)) {
    String cell(ImportColumn c) => switch (plan.columns[c]) {
      final at? when at < row.length => row[at].trim(),
      _ => '',
    };
    final line = i + 1;
    final date = parseAnyDate(cell(ImportColumn.date), plan.dates);
    var amount = minor(parseLoose(cell(ImportColumn.amount)));
    if (amount != null && plan.plusIsOut) amount = -amount;
    if (amount != null) {
      // A column that says which way it went beats the sign.
      final way = cell(ImportColumn.kind).toLowerCase();
      if (RegExp(r'^(dr|debit|out|expense|withdraw|paid)').hasMatch(way)) {
        amount = -amount.abs();
      } else if (RegExp(r'^(cr|credit|in\b|income|deposit)').hasMatch(way)) {
        amount = amount.abs();
      }
    }
    final out = minor(parseLoose(cell(ImportColumn.moneyOut)))?.abs() ?? 0;
    final into = minor(parseLoose(cell(ImportColumn.moneyIn)))?.abs() ?? 0;
    if (out != 0 || into != 0) amount = into - out;

    final problem = date == null
        ? 'No date'
        : amount == null || amount == 0
        ? 'No amount'
        : date.isAfter(store.today)
        ? 'Still to come'
        : ours && neither.contains(cell(ImportColumn.kind))
        ? 'Not income or spending'
        : null;
    if (problem != null) {
      result.add(ImportRow(line, problem: problem));
      continue;
    }
    final income = amount! > 0;
    final named = cell(ImportColumn.category);
    final known = byName[(income, named.toLowerCase())];
    final card = account.isDebitCard;
    final key = (date!, amount);
    final twin = (present[key] ?? 0) > 0;
    if (twin) present[key] = present[key]! - 1;
    String short(String s, int most) =>
        s.length <= most ? s : s.substring(0, most);
    result.add(
      ImportRow(
        line,
        newCategory: known == null && named.isNotEmpty
            ? short(named, 40)
            : null,
        tx: Tx(
          id: newId(),
          kind: income ? TxKind.income : TxKind.expense,
          amount: amount.abs(),
          accountId: card ? account.linkedAccountId! : account.id,
          cardId: card ? account.id : null,
          categoryId:
              known ?? (income ? Category.otherIncome : Category.otherExpense),
          date: date,
          payee: short(cell(ImportColumn.payee), 80),
          note: short(cell(ImportColumn.note), 500),
          // Keeps the order of the file within a day.
          createdAt: now + i,
        ),
      )..duplicate = twin,
    );
  }
  return result;
}

int _toMinor(Currency c, double v) => (v * c.scale).round();

/// What to save for [chosen], with a category for each new name.
(List<Tx>, List<Category>) finishImport(List<ImportRow> chosen) {
  final made = <(bool, String), Category>{};
  final txs = [
    for (final r in chosen)
      if (r.newCategory case final name?)
        () {
          final income = r.tx!.kind == TxKind.income;
          final c = made[(income, name.toLowerCase())] ??= Category(
            id: newId(),
            name: name,
            income: income,
            icon: 'other',
          );
          return Tx.fromMap({...r.tx!.toMap(), 'category_id': c.id});
        }()
      else
        r.tx!,
  ];
  return (txs, made.values.toList());
}
