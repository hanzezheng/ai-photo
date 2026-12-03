import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

Future<ui.Image> decodeUiImage(Uint8List bytes, {int? targetWidth}) async {
  final codec = await ui.instantiateImageCodec(bytes, targetWidth: targetWidth);
  final frame = await codec.getNextFrame();
  return frame.image;
}

Future<Uint8List> downscale(Uint8List bytes, {int maxSide = 1600}) async {
  final image = await decodeUiImage(bytes);
  final width = image.width;
  final height = image.height;
  final longest = math.max(width, height);
  if (longest <= maxSide) {
    final raw = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return raw!.buffer.asUint8List();
  }
  image.dispose();
  final targetWidth = width >= height ? maxSide : math.max(1, (maxSide * width / height).round());
  final scaled = await decodeUiImage(bytes, targetWidth: targetWidth);
  final raw = await scaled.toByteData(format: ui.ImageByteFormat.png);
  scaled.dispose();
  return raw!.buffer.asUint8List();
}

class PreparedPhoto {
  const PreparedPhoto(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

Future<PreparedPhoto> preparePhoto(Uint8List raw) async {
  final bytes = await downscale(raw);
  final image = await decodeUiImage(bytes);
  final photo = PreparedPhoto(bytes, image.width, image.height);
  image.dispose();
  return photo;
}

Future<Uint8List> bakeImage(Uint8List bytes, {required int quarterTurns, required ui.Rect crop}) async {
  final source = await decodeUiImage(bytes);
  final turns = quarterTurns % 4;
  final rotated = await _rotate(source, turns);
  if (!identical(rotated, source)) source.dispose();
  final width = math.max(1, (crop.width * rotated.width).round());
  final height = math.max(1, (crop.height * rotated.height).round());
  final src = ui.Rect.fromLTWH(crop.left * rotated.width, crop.top * rotated.height, crop.width * rotated.width, crop.height * rotated.height);
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(rotated, src, ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), ui.Paint());
  final image = await recorder.endRecording().toImage(width, height);
  rotated.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<ui.Image> _rotate(ui.Image source, int turns) async {
  if (turns == 0) return source;
  final width = turns.isOdd ? source.height : source.width;
  final height = turns.isOdd ? source.width : source.height;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.translate(width / 2, height / 2);
  canvas.rotate(turns * math.pi / 2);
  canvas.translate(-source.width / 2, -source.height / 2);
  canvas.drawImage(source, ui.Offset.zero, ui.Paint());
  return recorder.endRecording().toImage(width, height);
}
