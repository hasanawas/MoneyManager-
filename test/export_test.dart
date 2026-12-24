import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wallet_wise/data/export.dart';
import 'package:wallet_wise/data/export_files.dart';
import 'package:wallet_wise/data/models.dart';
import 'package:wallet_wise/data/native_database.dart';
import 'package:wallet_wise/data/report.dart';
import 'package:wallet_wise/data/store.dart';
import 'package:xml/xml.dart';

import 'helpers.dart';

/// Set SHOTS to a folder to save the files there and look at them.
final shots = Platform.environment['SHOTS'];

MoneyStore filled() => newStore()
  ..saveAccount(bank)
  ..saveAccount(card)
  ..saveAccount(debit)
  ..saveTransaction(
    tx(
      TxKind.income,
      500000,
      'bank',
      d(2026, 12, 1),
      category: 'salary',
      payee: 'Work & Co <Ltd>',
    ),
  )
  ..saveTransaction(
    tx(
      TxKind.expense,
      123456,
      'bank',
      d(2026, 12, 3),
      category: 'groceries',
      card: 'debit',
      payee: 'කඩේ தமிழ் ☕',
    ),
  )
  ..saveTransaction(
    tx(
      TxKind.expense,
      2050,
      'card',
      d(2026, 11, 30),
      category: 'fun',
      payee: '=1+1 "x"\u0007',
    ),
  )
  ..saveTransaction(
    tx(TxKind.transfer, 70000, 'bank', d(2026, 12, 5), to: 'card'),
  );

String unzip(List<int> bytes, String name) =>
    utf8.decode(ZipDecoder().decodeBytes(bytes).findFile(name)!.content);

Future<String> logo() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    const ui.Rect.fromLTWH(0, 0, 200, 80),
    ui.Paint()..color = const ui.Color(0xFF10B981),
  );
  final image = await recorder.endRecording().toImage(200, 80);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return base64Encode(png!.buffer.asUint8List());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(
    () => (FontLoader(
      'Figtree',
    )..addFont(rootBundle.load('assets/fonts/Figtree-400.ttf'))).load(),
  );

  const all = ExportSpec(
    id: 'x',
    name: 'Everything',
    range: ReportRange.allTime,
    kinds: {...TxKind.values},
    columns: ExportColumn.values,
  );

  test('choose dates, kinds, accounts, categories and order', () {
    final s = filled();
    Iterable<int> amounts(ExportSpec e) =>
        buildExport(s, e).transactions.map((t) => t.amount);

    expect(amounts(all), [2050, 500000, 123456, 70000]);
    expect(amounts(const ExportSpec(id: '', name: '', oldestFirst: false)), [
      70000,
      123456,
      500000,
    ]);
    expect(
      amounts(const ExportSpec(id: '', name: '', kinds: {TxKind.expense})),
      [123456],
    );
    expect(
      amounts(
        const ExportSpec(
          id: '',
          name: '',
          range: ReportRange.allTime,
          accounts: {'card'},
        ),
      ),
      [2050, 70000],
    );
    expect(
      amounts(
        const ExportSpec(
          id: '',
          name: '',
          range: ReportRange.allTime,
          categories: {'fun'},
        ),
      ),
      [2050],
    );
  });

  test('totals leave transfers out', () {
    final data = buildExport(filled(), all);
    int total(ExportColumn c) => data.total(c, data.transactions);
    expect(total(ExportColumn.moneyIn), 500000);
    expect(total(ExportColumn.moneyOut), 125506);
    expect(total(ExportColumn.amount), 374494);
  });

  test('groups run in order, with every transaction once', () {
    final s = filled();
    Iterable<String> titles(ReportGroup g) => buildExport(
      s,
      ExportSpec(id: '', name: '', range: ReportRange.allTime, group: g),
    ).sections.map((x) => x.title);
    expect(titles(ReportGroup.month), ['November 2026', 'December 2026']);
    expect(titles(ReportGroup.category), [
      'Entertainment',
      'Groceries',
      'Salary',
      'Transfers',
    ]);
    expect(titles(ReportGroup.account), ['Bank', 'Bank debit', 'Visa']);
  });

  test('CSV has the chosen columns under their own names', () {
    final csv = utf8.decode(
      exportCsv(
        buildExport(
          filled(),
          const ExportSpec(
            id: '',
            name: '',
            format: ExportFormat.csv,
            range: ReportRange.allTime,
            columns: [
              ExportColumn.amount,
              ExportColumn.date,
              ExportColumn.payee,
            ],
            labels: {ExportColumn.payee: 'Shop'},
            dates: 'dd/MM/yyyy',
          ),
        ),
      ),
    );
    final lines = csv.replaceFirst('\uFEFF', '').split('\r\n');
    expect(lines.first, '"Amount","Date","Shop"');
    expect(lines[1], startsWith('-20.50,"30/11/2026","\'=1+1 ""x""'));
    expect(lines[3], '-1234.56,"03/12/2026","කඩේ தமிழ் ☕"');
  });

  for (final group in [null, ReportGroup.category]) {
    for (final wide in [false, true]) {
      test('every format opens, group: ${group?.name}, wide: $wide', () async {
        final s = filled();
        final picture = await logo();
        for (final format in ExportFormat.values) {
          final spec = ExportSpec(
            id: 'x',
            name: 'December & more',
            format: format,
            range: ReportRange.allTime,
            kinds: const {...TxKind.values},
            columns: wide
                ? ExportColumn.values
                : const ExportSpec(id: '', name: '').columns,
            labels: const {ExportColumn.amount: 'මුදල'},
            group: group,
            heading: 'Hasan’s shop',
            logo: picture,
            color: 0xFF047857,
            landscape: wide,
          );
          final bytes = await makeExport(buildExport(s, spec));
          if (shots != null) {
            final name = '${group?.name ?? 'plain'}-${wide ? 'wide' : 'tall'}';
            File('$shots/export-$name.${format.extension}')
                .writeAsBytesSync(bytes);
          }
          switch (format) {
            case ExportFormat.pdf:
              expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
            case ExportFormat.excel:
              for (final part in [
                '[Content_Types].xml',
                'xl/workbook.xml',
                'xl/styles.xml',
              ]) {
                XmlDocument.parse(unzip(bytes, part));
              }
              final sheet = unzip(bytes, 'xl/worksheets/sheet1.xml');
              XmlDocument.parse(sheet);
              expect(sheet, contains('<v>-1234.56</v>'));
              expect(sheet, contains('Work &amp; Co &lt;Ltd&gt;'));
            case ExportFormat.word:
              final text = unzip(bytes, 'word/document.xml');
              XmlDocument.parse(text);
              expect(text, contains('කඩේ தமிழ் ☕'));
              expect(text, contains('-1,234.56'));
            case ExportFormat.csv:
              expect(bytes, isNotEmpty);
          }
        }
      });
    }
  }

  test('layouts are saved, and follow a deleted category', () {
    final db = openMoneyInMemory();
    final s = newStore(db: db);
    expect(s.exports, hasLength(2));
    final mine = ExportSpec(
      id: 'mine',
      name: 'Mine',
      format: ExportFormat.word,
      range: ReportRange.custom,
      from: d(2026, 1, 2),
      to: d(2026, 3, 4),
      kinds: const {TxKind.income},
      accounts: const {'bank'},
      categories: const {'fun'},
      columns: const [ExportColumn.note, ExportColumn.date],
      labels: const {ExportColumn.note: 'Remark'},
      group: ReportGroup.payee,
      oldestFirst: false,
      totals: false,
      heading: 'Me',
      logo: 'AAAA',
      color: 0xFF1F1F1F,
      dates: 'yyyy-MM-dd',
      letter: true,
      landscape: true,
    );
    s
      ..saveExport(mine)
      ..deleteExport('statement');
    final again = newStore(db: db);
    expect(again.exports.map((e) => e.id), ['everything', 'mine']);
    expect(again.exports.last.toJson(), mine.toJson());
    again.deleteCategory(again.category('fun')!);
    expect(again.exports.last.categories, {Category.otherExpense});
  });
}
