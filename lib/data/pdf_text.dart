import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Text for PDFs in any language. The app's font has Latin letters only, and
/// PDFs can't join up scripts such as Sinhala, Tamil or Arabic. Text the font
/// can't write is drawn by the phone, which can, and placed as a picture.
class PdfText {
  PdfText._(this.regular, this.bold, this._known);

  final pw.Font regular, bold;
  final Set<int> _known;
  final _pictures = <(String, double, bool, int), (pw.ImageProvider, double)>{};

  /// How many times sharper than the page the pictures are.
  static const _sharpness = 4.0;

  static Future<PdfText> load() async {
    final data = await rootBundle.load('assets/fonts/Figtree-400.ttf');
    return PdfText._(
      pw.Font.ttf(data),
      pw.Font.ttf(await rootBundle.load('assets/fonts/Figtree-700.ttf')),
      TtfParser(data).charToGlyphIndexMap.keys.toSet(),
    );
  }

  bool _writable(String s) =>
      s.runes.every((r) => r == 10 || _known.contains(r));

  /// Must run for every text before [text] is asked to show it.
  Future<void> prepare(
    Iterable<String> all, {
    required double size,
    required double width,
    required PdfColor color,
    bool bold = false,
  }) async {
    for (final s in all.toSet()) {
      final key = (s, size, bold, color.toInt());
      if (_writable(s) || _pictures.containsKey(key)) continue;
      final paragraph =
          (ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: 'Figtree'))
                ..pushStyle(
                  ui.TextStyle(
                    color: ui.Color(color.toInt()),
                    fontSize: size * _sharpness,
                    fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
                  ),
                )
                ..addText(s))
              .build()
            ..layout(ui.ParagraphConstraints(width: width * _sharpness));
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawParagraph(paragraph, ui.Offset.zero);
      final image = await recorder.endRecording().toImage(
        paragraph.longestLine.ceil() + 1,
        paragraph.height.ceil() + 1,
      );
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      _pictures[key] = (
        pw.RawImage(
          bytes: bytes!.buffer.asUint8List(),
          width: image.width,
          height: image.height,
        ),
        image.width / _sharpness,
      );
      image.dispose();
      paragraph.dispose();
    }
  }

  pw.Widget text(
    String s, {
    required double size,
    required PdfColor color,
    bool bold = false,
    int? maxLines,
    pw.TextAlign? align,
  }) => switch (_pictures[(s, size, bold, color.toInt())]) {
    (final picture, final width) => pw.Image(picture, width: width),
    null => pw.Text(
      s,
      maxLines: maxLines,
      textAlign: align,
      style: pw.TextStyle(
        fontSize: size,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : null,
      ),
    ),
  };
}
