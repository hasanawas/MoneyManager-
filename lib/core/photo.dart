import 'dart:typed_data';
import 'dart:ui' as ui;

/// Makes a logo small enough to keep, without cutting anything off. Throws if
/// [bytes] isn't a picture.
Future<Uint8List> smallLogo(Uint8List bytes, {int side = 400}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) => w <= side && h <= side
        ? const ui.TargetImageSize()
        : w > h
        ? ui.TargetImageSize(width: side)
        : ui.TargetImageSize(height: side),
  );
  final image = (await codec.getNextFrame()).image;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  codec.dispose();
  return png!.buffer.asUint8List();
}

/// Cuts the middle square out of a picture and makes it small enough to keep
/// with the rest of the data. Throws if [bytes] isn't a picture.
Future<Uint8List> squarePhoto(Uint8List bytes, {int side = 256}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    // Reading a large photo at a smaller size saves a lot of memory.
    getTargetSize: (w, h) => w < h
        ? ui.TargetImageSize(width: side)
        : ui.TargetImageSize(height: side),
  );
  final image = (await codec.getNextFrame()).image;
  final recorder = ui.PictureRecorder();
  final target = side.toDouble();
  final cut = image.width < image.height ? image.width : image.height;
  ui.Canvas(recorder).drawImageRect(
    image,
    ui.Rect.fromCenter(
      center: ui.Offset(image.width / 2, image.height / 2),
      width: cut.toDouble(),
      height: cut.toDouble(),
    ),
    ui.Rect.fromLTWH(0, 0, target, target),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final small = await recorder.endRecording().toImage(side, side);
  final png = await small.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  small.dispose();
  codec.dispose();
  return png!.buffer.asUint8List();
}
