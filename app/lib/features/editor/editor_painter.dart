import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../domain/editor_document.dart';

Color colorFromHex(String input, [Color fallback = const Color(0xFF2C2825)]) {
  var hex = input.replaceAll('#', '').trim();
  if (hex.length == 6) hex = 'FF$hex';
  final value = int.tryParse(hex, radix: 16);
  if (value == null) return fallback;
  return Color(value);
}

Rect coverSource(double imageWidth, double imageHeight, double aspect) {
  final imageAspect = imageWidth / imageHeight;
  if (imageAspect > aspect) {
    final width = imageHeight * aspect;
    return Rect.fromLTWH((imageWidth - width) / 2, 0, width, imageHeight);
  }
  final height = imageWidth / aspect;
  return Rect.fromLTWH(0, (imageHeight - height) / 2, imageWidth, height);
}

Rect layerRect(EditorLayer layer, Size size) {
  return Rect.fromLTWH(layer.x * size.width, layer.y * size.height, layer.w * size.width, layer.h * size.height);
}

bool layerContains(EditorLayer layer, Size size, Offset point) {
  final rect = layerRect(layer, size);
  final center = rect.center;
  final delta = point - center;
  final cosine = math.cos(-layer.rotation);
  final sine = math.sin(-layer.rotation);
  final local = Offset(delta.dx * cosine - delta.dy * sine, delta.dx * sine + delta.dy * cosine) + center;
  return rect.contains(local);
}

String? hitTestDocument(EditorDocument document, Size size, Offset point) {
  final layers = [...document.layers]..sort((a, b) => b.z.compareTo(a.z));
  for (final layer in layers) {
    if (!layer.locked && layerContains(layer, size, point)) return layer.id;
  }
  return null;
}

void paintDocument(Canvas canvas, Size size, EditorDocument document, ui.Image? photo, {String? selectedId}) {
  final colors = document.background.colors.map(colorFromHex).toList();
  final paint = Paint();
  if (document.background.type == 'gradient' && colors.length > 1) {
    final angle = document.background.angle * math.pi / 180;
    paint.shader = LinearGradient(
      begin: Alignment(-math.cos(angle), -math.sin(angle)),
      end: Alignment(math.cos(angle), math.sin(angle)),
      colors: colors,
    ).createShader(Offset.zero & size);
  } else {
    paint.color = colors.isEmpty ? const Color(0xFFF6F1EB) : colors.first;
  }
  canvas.drawRect(Offset.zero & size, paint);

  final layers = [...document.layers]..sort((a, b) => a.z.compareTo(b.z));
  for (final layer in layers) {
    _paintLayer(canvas, size, layer, photo);
  }
  if (selectedId == null) return;
  final selected = document.layer(selectedId);
  if (selected == null) return;
  final rect = layerRect(selected, size);
  canvas.save();
  canvas.translate(rect.center.dx, rect.center.dy);
  canvas.rotate(selected.rotation);
  canvas.translate(-rect.center.dx, -rect.center.dy);
  final border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..color = const Color(0xFFE07A5F);
  canvas.drawRect(rect.deflate(1), border);
  final handle = Paint()..color = Colors.white;
  for (final corner in [rect.topLeft, rect.topRight, rect.bottomLeft, rect.bottomRight]) {
    canvas.drawCircle(corner, 6, handle);
    canvas.drawCircle(corner, 6, border);
  }
  canvas.restore();
}

void _paintLayer(Canvas canvas, Size size, EditorLayer layer, ui.Image? photo) {
  final rect = layerRect(layer, size);
  canvas.save();
  canvas.translate(rect.center.dx, rect.center.dy);
  canvas.rotate(layer.rotation);
  canvas.translate(-rect.center.dx, -rect.center.dy);
  switch (layer.type) {
    case LayerType.image:
      _paintImage(canvas, rect, layer, photo);
    case LayerType.text:
      _paintText(canvas, rect, layer, size);
    case LayerType.sticker:
      _paintSticker(canvas, rect, layer);
    case LayerType.decoration:
      _paintDecoration(canvas, rect, layer);
  }
  canvas.restore();
}

void _paintImage(Canvas canvas, Rect rect, EditorLayer layer, ui.Image? photo) {
  final radius = ((layer.props['radius'] as num?)?.toDouble() ?? 0) * rect.shortestSide;
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  if (photo == null) {
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFE7DED4));
    return;
  }
  canvas.save();
  canvas.clipRRect(rrect);
  final src = coverSource(photo.width.toDouble(), photo.height.toDouble(), rect.width / rect.height);
  canvas.drawImageRect(photo, src, rect, Paint()..filterQuality = FilterQuality.medium);
  canvas.restore();
}

void _paintText(Canvas canvas, Rect rect, EditorLayer layer, Size size) {
  final scale = (layer.props['fontScale'] as num?)?.toDouble() ?? 0.05;
  final align = switch (layer.props['align']) {
    'center' => TextAlign.center,
    'right' => TextAlign.right,
    _ => TextAlign.left,
  };
  final painter = TextPainter(
    text: TextSpan(
      text: layer.text,
      style: GoogleFonts.notoSansSc(
        color: colorFromHex(layer.props['color']?.toString() ?? '#2C2825'),
        fontSize: math.max(10, scale * size.width),
        fontWeight: layer.props['fontWeight'] == 'bold' ? FontWeight.w700 : FontWeight.w500,
        height: 1.15,
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
    maxLines: 3,
    ellipsis: '…',
  )..layout(maxWidth: math.max(8, rect.width));
  final dx = switch (align) {
    TextAlign.center => rect.left + (rect.width - painter.width) / 2,
    TextAlign.right => rect.right - painter.width,
    _ => rect.left,
  };
  painter.paint(canvas, Offset(dx, rect.top + (rect.height - painter.height) / 2));
}

void _paintSticker(Canvas canvas, Rect rect, EditorLayer layer) {
  final color = colorFromHex(layer.props['color']?.toString() ?? '#E07A5F');
  final kind = layer.props['kind']?.toString() ?? 'sparkle';
  final paint = Paint()..color = color;
  switch (kind) {
    case 'heart':
      canvas.drawPath(_heart(rect), paint);
    case 'star':
      canvas.drawPath(_star(rect, 5), paint);
    case 'blossom':
      for (var i = 0; i < 5; i++) {
        final angle = -math.pi / 2 + i * math.pi * 2 / 5;
        final center = rect.center + Offset(math.cos(angle), math.sin(angle)) * rect.shortestSide * 0.28;
        canvas.drawCircle(center, rect.shortestSide * 0.22, paint);
      }
      canvas.drawCircle(rect.center, rect.shortestSide * 0.16, Paint()..color = const Color(0xFFFFF8F3));
    case 'tape':
      canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(rect.shortestSide * 0.08), const Radius.circular(6)), paint..color = color.withValues(alpha: 0.85));
    case 'sun':
      canvas.drawCircle(rect.center, rect.shortestSide * 0.22, paint);
      final ray = Paint()
        ..color = color
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final angle = i * math.pi / 4;
        final inner = Offset(math.cos(angle), math.sin(angle)) * rect.shortestSide * 0.32;
        final outer = Offset(math.cos(angle), math.sin(angle)) * rect.shortestSide * 0.46;
        canvas.drawLine(rect.center + inner, rect.center + outer, ray);
      }
    case 'moon':
      canvas.saveLayer(rect.inflate(2), Paint());
      canvas.drawCircle(rect.center.translate(-rect.width * 0.05, 0), rect.shortestSide * 0.34, paint);
      canvas.drawCircle(
        rect.center.translate(rect.width * 0.16, -rect.height * 0.08),
        rect.shortestSide * 0.28,
        Paint()..blendMode = BlendMode.dstOut,
      );
      canvas.restore();
    case 'camera':
      final body = RRect.fromRectAndRadius(rect.deflate(rect.shortestSide * 0.12), Radius.circular(rect.shortestSide * 0.12));
      canvas.drawRRect(body, paint);
      canvas.drawCircle(rect.center, rect.shortestSide * 0.16, Paint()..color = const Color(0xFFFFF8F3));
    default:
      canvas.drawPath(_star(rect, 4), paint);
      canvas.drawCircle(rect.center, rect.shortestSide * 0.08, Paint()..color = const Color(0xFFFFF8F3));
  }
}

void _paintDecoration(Canvas canvas, Rect rect, EditorLayer layer) {
  final color = colorFromHex(layer.props['color']?.toString() ?? '#FFFFFF');
  final kind = layer.props['kind']?.toString() ?? 'frame';
  if (kind == 'bar') {
    canvas.drawRect(rect, Paint()..color = color);
    return;
  }
  if (kind == 'dots') {
    final paint = Paint()..color = color;
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(Offset(rect.left + rect.width * (i + 0.5) / 5, rect.center.dy), 4, paint);
    }
    return;
  }
  if (kind == 'line') {
    canvas.drawLine(rect.centerLeft, rect.centerRight, Paint()..color = color..strokeWidth = 4..strokeCap = StrokeCap.round);
    return;
  }
  final stroke = ((layer.props['stroke'] as num?)?.toDouble() ?? 3);
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke
    ..color = color;
  canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(stroke), Radius.circular(rect.shortestSide * 0.04)), paint);
}

Path _heart(Rect rect) {
  final path = Path()..moveTo(rect.center.dx, rect.bottom - rect.height * 0.06);
  path.cubicTo(rect.left - rect.width * 0.02, rect.top + rect.height * 0.55, rect.left + rect.width * 0.12, rect.top, rect.center.dx, rect.top + rect.height * 0.34);
  path.cubicTo(rect.right - rect.width * 0.12, rect.top, rect.right + rect.width * 0.02, rect.top + rect.height * 0.55, rect.center.dx, rect.bottom - rect.height * 0.06);
  path.close();
  return path;
}

Path _star(Rect rect, int points) {
  final path = Path();
  final outer = rect.shortestSide / 2;
  final inner = outer * 0.42;
  for (var i = 0; i < points * 2; i++) {
    final radius = i.isEven ? outer : inner;
    final angle = -math.pi / 2 + i * math.pi / points;
    final point = rect.center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  path.close();
  return path;
}

Future<Uint8List> exportPng(EditorDocument document, ui.Image? photo) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = Size(document.canvasWidth.toDouble(), document.canvasHeight.toDouble());
  paintDocument(canvas, size, document, photo);
  final image = await recorder.endRecording().toImage(document.canvasWidth, document.canvasHeight);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

class StillCanvas extends StatefulWidget {
  const StillCanvas({super.key, required this.document, this.photo});

  final EditorDocument document;
  final ui.Image? photo;

  @override
  State<StillCanvas> createState() => _StillCanvasState();
}

class _StillCanvasState extends State<StillCanvas> {
  @override
  void initState() {
    super.initState();
    GoogleFonts.pendingFonts().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: widget.document.canvasWidth / widget.document.canvasHeight,
      child: CustomPaint(
        painter: _DocumentPainter(widget.document, widget.photo),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class StickerThumbPainter extends CustomPainter {
  StickerThumbPainter(this.kind);

  final String kind;

  @override
  void paint(Canvas canvas, Size size) {
    _paintSticker(
      canvas,
      Offset.zero & size,
      EditorLayer(id: 'thumb', type: LayerType.sticker, x: 0, y: 0, w: 1, h: 1, props: {'kind': kind, 'color': '#E07A5F'}),
    );
  }

  @override
  bool shouldRepaint(covariant StickerThumbPainter oldDelegate) => oldDelegate.kind != kind;
}

class _DocumentPainter extends CustomPainter {
  _DocumentPainter(this.document, this.photo);

  final EditorDocument document;
  final ui.Image? photo;

  @override
  void paint(Canvas canvas, Size size) => paintDocument(canvas, size, document, photo);

  @override
  bool shouldRepaint(covariant _DocumentPainter oldDelegate) => true;
}
