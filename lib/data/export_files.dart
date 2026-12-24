import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

import '../core/dates.dart';
import 'export.dart';
import 'export_pdf.dart';
import 'store.dart';

Future<List<int>> makeExport(ExportData data) async =>
    switch (data.spec.format) {
      ExportFormat.pdf => await exportPdf(data),
      ExportFormat.excel => exportExcel(data),
      ExportFormat.word => exportWord(data),
      ExportFormat.csv => exportCsv(data),
    };

/// Only the column names and rows, so other programs can read it.
List<int> exportCsv(ExportData data) {
  final columns = data.spec.columns;
  final lines = [
    columns.map((c) => csvCell(data.spec.labelOf(c))).join(','),
    for (final t in data.transactions)
      columns
          .map(
            (c) => c.isMoney
                ? data.text(c, t).replaceAll(',', '')
                : csvCell(data.text(c, t)),
          )
          .join(','),
  ];
  return csvBytes('${lines.join('\r\n')}\r\n');
}

const _declaration = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
const _package = 'http://schemas.openxmlformats.org/package/2006';
const _office =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Office refuses a whole file over one character that XML doesn't allow.
String _xml(String s) => const HtmlEscape(HtmlEscapeMode.element)
    .convert(
      s.replaceAll(
        RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]'),
        '',
      ),
    )
    .replaceAll('"', '&quot;');

String _hex(int color) =>
    (color & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

Uint8List _zip(Map<String, Object> files) {
  final archive = Archive();
  for (final MapEntry(:key, :value) in files.entries) {
    archive.addFile(
      ArchiveFile.bytes(
        key,
        value is String
            ? utf8.encode('$_declaration$value')
            : value as Uint8List,
      ),
    );
  }
  return ZipEncoder().encodeBytes(archive);
}

String _relationships(Map<String, (String, String)> all) =>
    '<Relationships xmlns="$_package/relationships">'
    '${[for (final MapEntry(:key, value: (type, target)) in all.entries) '<Relationship Id="$key" Type="$_office/$type" Target="$target"/>'].join()}'
    '</Relationships>';

/// Dates and amounts are real ones, so Excel can sort and add them up.
Uint8List exportExcel(ExportData data) {
  final spec = data.spec;
  final columns = spec.columns;
  final currency = data.store.currency;
  final decimals = currency.decimals;
  // The order of the styles below.
  const title = 1, quiet = 2, header = 3, date = 4, amount = 5;
  const bold = 6, total = 7, headerRight = 8;

  String letter(int i) => String.fromCharCode(65 + i);
  final rows = <String>[];
  void row(List<String> cells) =>
      rows.add('<row r="${rows.length + 1}">${cells.join()}</row>');
  String ref(int column) => '${letter(column)}${rows.length + 1}';
  String words(int column, String s, [int style = 0]) => s.isEmpty
      ? '<c r="${ref(column)}" s="$style"/>'
      : '<c r="${ref(column)}" s="$style" t="inlineStr"><is>'
            '<t xml:space="preserve">${_xml(s)}</t></is></c>';
  // From whole numbers, so no cent is lost to rounding.
  String number(int column, int minor, int style) =>
      '<c r="${ref(column)}" s="$style"><v>'
      '${data.number(minor).replaceAll(',', '')}</v></c>';

  if (spec.heading.isNotEmpty) row([words(0, spec.heading, bold)]);
  row([words(0, spec.name, title)]);
  row([words(0, data.about, quiet)]);
  row([]);
  row([
    for (final (i, c) in columns.indexed)
      words(i, spec.labelOf(c), c.isMoney ? headerRight : header),
  ]);
  final headerRow = rows.length;

  void totals(String label, Iterable<ExportSection> of) => row([
    for (final (i, c) in columns.indexed)
      if (c.isMoney)
        number(i, data.total(c, of.expand((s) => s.transactions)), total)
      else
        words(i, i == 0 ? label : '', total),
  ]);

  for (final s in data.sections) {
    if (s.title.isNotEmpty) row([words(0, s.title, bold)]);
    for (final t in s.transactions) {
      row([
        for (final (i, c) in columns.indexed)
          if (c == ExportColumn.date)
            '<c r="${ref(i)}" s="$date"><v>'
                '${daysBetween(DateTime(1899, 12, 30), t.date)}</v></c>'
          else if (data.money(c, t) case final minor?)
            number(i, minor, amount)
          else
            words(i, data.text(c, t)),
      ]);
    }
    if (data.showsTotals && s.title.isNotEmpty) {
      totals('Total ${s.title}', [s]);
    }
  }
  final lastRow = rows.length;
  if (data.showsTotals) totals('Total', data.sections);

  final money = decimals == 0 ? '#,##0' : '#,##0.${'0' * decimals}';
  final days = spec.dates.toLowerCase();
  final sheet =
      '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      '<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>'
      '<sheetViews><sheetView workbookViewId="0"><pane ySplit="$headerRow" '
      'topLeftCell="A${headerRow + 1}" activePane="bottomLeft" state="frozen"/>'
      '</sheetView></sheetViews>'
      '<cols>${[for (final (i, c) in columns.indexed) '<col min="${i + 1}" max="${i + 1}" width="${c.width * 10}" customWidth="1"/>'].join()}</cols>'
      '<sheetData>${rows.join()}</sheetData>'
      // Filtering would mix up the headings and totals of groups.
      '${spec.group == null && lastRow > headerRow ? '<autoFilter ref="A$headerRow:${letter(columns.length - 1)}$lastRow"/>' : ''}'
      // Printed, every column fits on one page across.
      '<pageSetup orientation="landscape" fitToWidth="1" fitToHeight="0"/>'
      '</worksheet>';
  final color = _hex(spec.color);
  String font(String inside) => '<font>$inside<name val="Calibri"/></font>';
  String style({
    int fmt = 0,
    int font = 0,
    int fill = 0,
    int border = 0,
    bool right = false,
  }) =>
      '<xf numFmtId="$fmt" fontId="$font" fillId="$fill" borderId="$border" xfId="0" '
      'applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1">'
      '${right ? '<alignment horizontal="right"/>' : ''}</xf>';
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  return _zip({
    '[Content_Types].xml':
        '<Types xmlns="$_package/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '</Types>',
    '_rels/.rels': _relationships({
      'rId1': ('officeDocument', 'xl/workbook.xml'),
    }),
    'xl/_rels/workbook.xml.rels': _relationships({
      'rId1': ('worksheet', 'worksheets/sheet1.xml'),
      'rId2': ('styles', 'styles.xml'),
    }),
    'xl/workbook.xml':
        '<workbook xmlns="$main" xmlns:r="$_office"><sheets>'
        '<sheet name="Transactions" sheetId="1" r:id="rId1"/></sheets></workbook>',
    'xl/styles.xml':
        '<styleSheet xmlns="$main">'
        '<numFmts count="2"><numFmt numFmtId="164" formatCode="$days"/>'
        '<numFmt numFmtId="165" formatCode="$money"/></numFmts>'
        '<fonts count="5">'
        '${font('<sz val="11"/>')}'
        '${font('<b/><sz val="16"/><color rgb="FF$color"/>')}'
        '${font('<sz val="11"/><color rgb="FF52617A"/>')}'
        '${font('<b/><sz val="11"/><color rgb="FFFFFFFF"/>')}'
        '${font('<b/><sz val="11"/><color rgb="FF$color"/>')}'
        '</fonts>'
        '<fills count="3"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FF$color"/></patternFill></fill></fills>'
        '<borders count="2"><border><left/><right/><top/><bottom/><diagonal/></border>'
        '<border><left/><right/><top style="thin"><color rgb="FF$color"/></top><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="9">'
        '${style()}'
        '${style(font: 1)}'
        '${style(font: 2)}'
        '${style(font: 3, fill: 2)}'
        '${style(fmt: 164)}'
        '${style(fmt: 165)}'
        '${style(font: 4)}'
        '${style(fmt: 165, font: 4, border: 1)}'
        '${style(font: 3, fill: 2, right: true)}'
        '</cellXfs></styleSheet>',
    'xl/worksheets/sheet1.xml': sheet,
  });
}

Uint8List exportWord(ExportData data) {
  final spec = data.spec;
  final columns = spec.columns;
  final color = _hex(spec.color);
  // Paper sizes in twentieths of a point.
  final (short, long) = spec.letter ? (12240, 15840) : (11906, 16838);
  final (width, height) = spec.landscape ? (long, short) : (short, long);
  const margin = 1000;
  final share =
      (width - 2 * margin) / columns.fold(0.0, (sum, c) => sum + c.width);
  int widthOf(ExportColumn c) => (c.width * share).floor();

  String run(String s, {int size = 18, bool bold = false, String? ink}) =>
      '<w:r><w:rPr>${bold ? '<w:b/><w:bCs/>' : ''}'
      '${ink == null ? '' : '<w:color w:val="$ink"/>'}'
      '<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr>'
      '<w:t xml:space="preserve">${_xml(s)}</w:t></w:r>';
  String paragraph(
    String inside, {
    bool right = false,
    int after = 0,
    bool keep = false,
  }) =>
      '<w:p><w:pPr>${keep ? '<w:keepNext/>' : ''}<w:spacing w:before="0" w:after="$after"/>'
      '${right ? '<w:jc w:val="right"/>' : ''}</w:pPr>$inside</w:p>';
  String cell(ExportColumn c, String inside, {String? fill}) =>
      '<w:tc><w:tcPr><w:tcW w:w="${widthOf(c)}" w:type="dxa"/>'
      '${fill == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>'}'
      '</w:tcPr>${paragraph(inside, right: c.isMoney)}</w:tc>';

  String table(ExportSection s) =>
      '<w:tbl><w:tblPr><w:tblW w:w="0" w:type="auto"/><w:tblBorders>'
      '<w:bottom w:val="single" w:sz="4" w:color="D9E0E8"/>'
      '<w:insideH w:val="single" w:sz="4" w:color="D9E0E8"/></w:tblBorders>'
      '<w:tblLayout w:type="fixed"/><w:tblCellMar><w:top w:w="50" w:type="dxa"/>'
      '<w:left w:w="80" w:type="dxa"/><w:bottom w:w="50" w:type="dxa"/>'
      '<w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr>'
      '<w:tblGrid>${[for (final c in columns) '<w:gridCol w:w="${widthOf(c)}"/>'].join()}</w:tblGrid>'
      '<w:tr><w:trPr><w:cantSplit/><w:tblHeader/></w:trPr>'
      '${[for (final c in columns) cell(c, run(spec.labelOf(c), bold: true, ink: 'FFFFFF'), fill: color)].join()}</w:tr>'
      '${[
        for (final t in s.transactions) '<w:tr><w:trPr><w:cantSplit/></w:trPr>${[for (final c in columns) cell(c, run(data.text(c, t)))].join()}</w:tr>',
      ].join()}'
      '${data.showsTotals ? '<w:tr><w:trPr><w:cantSplit/></w:trPr>${[for (final (i, c) in columns.indexed) cell(c, run(c.isMoney
                  ? data.number(data.total(c, s.transactions))
                  : i == 0
                  ? 'Total'
                  : '', bold: true, ink: color))].join()}</w:tr>' : ''}'
      '</w:tbl>';

  final logo = spec.logoPng;
  var picture = '';
  if (logo != null) {
    final size = img.PngDecoder().startDecode(logo)!;
    // 9,525 units are one pixel; this makes it 48 points high at most.
    final scale = 609600 / size.height;
    final cy = 609600;
    final cx = (size.width * scale).round();
    picture = paragraph(
      '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="1" name="Logo"/>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<pic:pic><pic:nvPicPr><pic:cNvPr id="1" name="Logo"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
      '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r>',
      after: 120,
    );
  }

  final body = [
    picture,
    if (spec.heading.isNotEmpty)
      paragraph(run(spec.heading, size: 24, bold: true, ink: '52617A')),
    paragraph(run(spec.name, size: 44, bold: true, ink: color)),
    paragraph(run(data.about, size: 20, ink: '52617A'), after: 240),
    for (final s in data.sections) ...[
      if (s.title.isNotEmpty)
        paragraph(
          run(s.title, size: 26, bold: true, ink: color),
          after: 80,
          keep: true,
        ),
      table(s),
      paragraph('', after: 160),
    ],
    if (data.showsTotals && spec.group != null)
      for (final c in spec.columns.where((c) => c.isMoney))
        paragraph(
          run(
            'Total ${spec.labelOf(c).toLowerCase()}: '
            '${data.store.currency.code} ${data.number(data.total(c, data.transactions))}',
            size: 22,
            bold: true,
            ink: color,
          ),
          right: true,
        ),
  ].join();

  return _zip({
    '[Content_Types].xml':
        '<Types xmlns="$_package/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Default Extension="png" ContentType="image/png"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>',
    '_rels/.rels': _relationships({
      'rId1': ('officeDocument', 'word/document.xml'),
    }),
    'word/_rels/document.xml.rels': _relationships({
      if (logo != null) 'rId1': ('image', 'media/logo.png'),
    }),
    'word/media/logo.png': ?logo,
    'word/document.xml':
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:r="$_office" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<w:body>$body<w:sectPr><w:pgSz w:w="$width" w:h="$height"'
        '${spec.landscape ? ' w:orient="landscape"' : ''}/>'
        '<w:pgMar w:top="$margin" w:right="$margin" w:bottom="$margin" '
        'w:left="$margin" w:header="500" w:footer="500" w:gutter="0"/></w:sectPr>'
        '</w:body></w:document>',
  });
}
