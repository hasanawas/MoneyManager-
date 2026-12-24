import 'dart:math';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'export.dart';
import 'pdf_text.dart';

Future<Uint8List> exportPdf(ExportData data) async {
  final spec = data.spec;
  final columns = spec.columns;
  final texts = await PdfText.load();
  final color = PdfColor.fromInt(spec.color);
  const ink = PdfColor.fromInt(0xFF1B2434);
  const quiet = PdfColor.fromInt(0xFF52617A);
  const line = PdfColor.fromInt(0xFFD9E0E8);
  const margin = 40.0, padding = 5.0;

  final paper = spec.letter ? PdfPageFormat.letter : PdfPageFormat.a4;
  final page = spec.landscape ? paper.landscape : paper;
  final width = page.width - 2 * margin;
  final share = width / columns.fold(0.0, (sum, c) => sum + c.width);
  // Many columns need smaller letters to fit.
  final small = min(10.0, max(6.0, share * 1.7 / 7.5));

  await texts.prepare(
    [spec.name],
    size: 24,
    width: width,
    color: color,
    bold: true,
  );
  await texts.prepare(
    [spec.heading],
    size: 12,
    width: width,
    color: quiet,
    bold: true,
  );
  await texts.prepare(
    data.sections.map((s) => s.title),
    size: 13,
    width: width,
    color: color,
    bold: true,
  );
  String grandTotal(ExportColumn c) =>
      'Total ${spec.labelOf(c).toLowerCase()}: '
      '${data.store.currency.code} ${data.number(data.total(c, data.transactions))}';
  await texts.prepare(
    columns.where((c) => c.isMoney).map(grandTotal),
    size: 11,
    width: width,
    color: color,
    bold: true,
  );
  for (final c in columns) {
    final room = c.width * share - 2 * padding;
    await texts.prepare(
      [spec.labelOf(c)],
      size: small,
      width: room,
      color: PdfColors.white,
      bold: true,
    );
    if (c.isMoney) continue;
    await texts.prepare(
      data.transactions.map((t) => data.text(c, t)),
      size: small,
      width: room,
      color: ink,
    );
  }

  pw.Widget cell(
    ExportColumn c,
    String s, {
    PdfColor color = ink,
    bool bold = false,
  }) => pw.Container(
    padding: const pw.EdgeInsets.all(padding),
    alignment: c.isMoney ? pw.Alignment.topRight : pw.Alignment.topLeft,
    child: texts.text(
      s,
      size: small,
      color: color,
      bold: bold,
      align: c.isMoney ? pw.TextAlign.right : null,
    ),
  );

  pw.Widget table(ExportSection s) => pw.Table(
    border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: line)),
    columnWidths: {
      for (final (i, c) in columns.indexed)
        i: pw.FixedColumnWidth(c.width * share),
    },
    children: [
      pw.TableRow(
        repeat: true,
        decoration: pw.BoxDecoration(color: color),
        children: [
          for (final c in columns)
            cell(c, spec.labelOf(c), color: PdfColors.white, bold: true),
        ],
      ),
      for (final t in s.transactions)
        pw.TableRow(
          children: [for (final c in columns) cell(c, data.text(c, t))],
        ),
      if (data.showsTotals)
        pw.TableRow(
          children: [
            for (final (i, c) in columns.indexed)
              cell(
                c,
                c.isMoney
                    ? data.number(data.total(c, s.transactions))
                    : i == 0
                    ? 'Total'
                    : '',
                color: color,
                bold: true,
              ),
          ],
        ),
    ],
  );

  final logo = spec.logoPng;
  final doc =
      pw.Document(
        title: spec.name,
        creator: 'Wallet Wise Money Manager',
      )..addPage(
        pw.MultiPage(
          maxPages: 5000,
          pageTheme: pw.PageTheme(
            pageFormat: page,
            margin: const pw.EdgeInsets.all(margin),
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
            if (logo != null) ...[
              pw.Image(pw.MemoryImage(logo), height: 48),
              pw.SizedBox(height: 10),
            ],
            if (spec.heading.isNotEmpty)
              texts.text(spec.heading, size: 12, color: quiet, bold: true),
            texts.text(spec.name, size: 24, color: color, bold: true),
            pw.SizedBox(height: 4),
            pw.Text(data.about, style: const pw.TextStyle(color: quiet)),
            pw.SizedBox(height: 16),
            for (final s in data.sections) ...[
              if (s.title.isNotEmpty) ...[
                // Moves to the next page rather than stand alone at the bottom.
                pw.NewPage(freeSpace: 80),
                texts.text(s.title, size: 13, color: color, bold: true),
                pw.SizedBox(height: 6),
              ],
              table(s),
              pw.SizedBox(height: 16),
            ],
            if (data.showsTotals && spec.group != null)
              for (final c in columns.where((c) => c.isMoney))
                pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: texts.text(
                    grandTotal(c),
                    size: 11,
                    color: color,
                    bold: true,
                  ),
                ),
          ],
        ),
      );
  return doc.save();
}
