import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/dates.dart';
import 'models.dart';
import 'pdf_text.dart';
import 'report.dart';
import 'store.dart';

/// What a row is called on screen and on paper.
String reportRowName(MoneyStore store, ReportGroup group, String key) =>
    switch (group) {
      ReportGroup.category => store.category(key)?.name ?? 'Other',
      ReportGroup.account => store.account(key)?.name ?? 'Deleted account',
      ReportGroup.payee => key.isEmpty ? 'No name given' : key,
      ReportGroup.month => monthLabel(
        moneyMonth(parseDay(key), startDay: store.monthStart),
      ),
    };

String reportFilters(MoneyStore store, ReportSpec spec) => [
  if (spec.accounts.isNotEmpty)
    spec.accounts.map((id) => store.account(id)?.name).nonNulls.join(', '),
  if (spec.categories.isNotEmpty)
    spec.categories
        .map(store.categoryName)
        .where((s) => s.isNotEmpty)
        .join(', '),
].join(' · ');

Future<Uint8List> reportPdf(
  MoneyStore store,
  ReportSpec spec,
  Report report,
) async {
  final texts = await PdfText.load();
  const navy = PdfColor.fromInt(0xFF101D35);
  const quiet = PdfColor.fromInt(0xFF52617A);
  const line = PdfColor.fromInt(0xFFD9E0E8);
  const bar = PdfColor.fromInt(0xFF3D6FC4);
  const black = PdfColors.black;

  // Codes, not symbols: the font lacks some currency signs.
  String money(int minor) =>
      '${store.currency.code} ${store.currency.number(minor)}';
  final largest = report.rows.fold(1, (m, r) => r.amount > m ? r.amount : m);
  final filters = reportFilters(store, spec);
  final about = '${report.period}${filters.isEmpty ? '' : ' · $filters'}';
  String category(Tx t) =>
      t.categoryId == null ? 'Other' : store.categoryName(t.categoryId);
  String account(Tx t) => store.account(t.cardId ?? t.accountId)?.name ?? '';

  await texts.prepare(
    [spec.name],
    size: 24,
    width: 515,
    color: navy,
    bold: true,
  );
  await texts.prepare([about], size: 12, width: 515, color: quiet);
  await texts.prepare(
    report.rows.map((r) => reportRowName(store, spec.group, r.key)),
    size: 12,
    width: 360,
    color: black,
  );
  await texts.prepare(
    report.transactions.expand((t) => [t.payee, category(t), account(t)]),
    size: 10,
    width: 105,
    color: black,
  );

  final doc =
      pw.Document(
        title: spec.name,
        creator: 'Wallet Wise Money Manager',
      )..addPage(
        pw.MultiPage(
          maxPages: 2000,
          pageTheme: pw.PageTheme(
            pageFormat: PdfPageFormat.a4,
            margin: const pw.EdgeInsets.all(40),
            theme: pw.ThemeData.withFont(base: texts.regular, bold: texts.bold),
          ),
          footer: (c) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Page ${c.pageNumber} of ${c.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: quiet),
            ),
          ),
          build: (_) => [
            texts.text(spec.name, size: 24, color: navy, bold: true),
            pw.SizedBox(height: 4),
            texts.text(about, size: 12, color: quiet),
            pw.SizedBox(height: 20),
            pw.Text(
              spec.income ? 'Total income' : 'Total spent',
              style: const pw.TextStyle(color: quiet),
            ),
            pw.Text(
              money(report.total),
              style: pw.TextStyle(
                fontSize: 20,
                color: navy,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 20),
            for (final r in report.rows)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 10),
                child: pw.Column(
                  children: [
                    pw.Row(
                      children: [
                        pw.Expanded(
                          child: pw.Align(
                            alignment: pw.Alignment.centerLeft,
                            child: texts.text(
                              reportRowName(store, spec.group, r.key),
                              size: 12,
                              color: black,
                              maxLines: 1,
                            ),
                          ),
                        ),
                        pw.Text(
                          '${(r.amount * 100 / report.total).round()}%   ',
                          style: const pw.TextStyle(color: quiet),
                        ),
                        pw.Text(money(r.amount)),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Align(
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Container(
                        height: 5,
                        width: 515 * r.amount / largest,
                        decoration: const pw.BoxDecoration(
                          color: bar,
                          borderRadius: pw.BorderRadius.all(
                            pw.Radius.circular(2.5),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            pw.SizedBox(height: 16),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Name', 'Category', 'Account', 'Amount'],
              data: [
                for (final t in report.transactions)
                  [
                    longDay(t.date),
                    for (final s in [t.payee, category(t), account(t)])
                      texts.text(s, size: 10, color: black),
                    store.currency.number(t.amount),
                  ],
              ],
              headerStyle: pw.TextStyle(
                fontSize: 10,
                color: navy,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 10),
              border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: line),
              ),
              headerAlignments: {4: pw.Alignment.centerRight},
              cellAlignments: {4: pw.Alignment.centerRight},
              columnWidths: {
                0: const pw.FixedColumnWidth(72),
                4: const pw.FixedColumnWidth(85),
              },
            ),
          ],
        ),
      );
  return doc.save();
}
