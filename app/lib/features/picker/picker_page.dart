import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../state/app_state.dart';
import 'image_ops.dart';

class PickerPage extends ConsumerStatefulWidget {
  const PickerPage({super.key});

  @override
  ConsumerState<PickerPage> createState() => _PickerPageState();
}

class _PickerPageState extends ConsumerState<PickerPage> {
  final _photos = <Uint8List>[];
  var _index = 0;
  var _turns = 0;
  var _crop = const Rect.fromLTWH(0, 0, 1, 1);
  var _resize = false;
  var _busy = false;
  var _askedCamera = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_askedCamera) return;
    _askedCamera = true;
    final camera = GoRouterState.of(context).uri.queryParameters['camera'] == '1';
    if (camera) {
      Future.microtask(() => _pick(ImageSource.camera));
    }
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final files = source == ImageSource.camera ? [await picker.pickImage(source: source, imageQuality: 92)].whereType<XFile>().toList() : await picker.pickMultiImage(imageQuality: 92);
      if (files.isEmpty) return;
      final next = <Uint8List>[];
      for (final file in files) {
        next.add(await downscale(await file.readAsBytes()));
      }
      setState(() {
        _photos.addAll(next);
        _index = _photos.length - 1;
        _resetCrop();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('没有拿到照片：$error')));
    }
  }

  Future<void> _sample() async {
    final data = await rootBundle.load('assets/sample.png');
    setState(() {
      _photos.add(data.buffer.asUint8List());
      _index = _photos.length - 1;
      _resetCrop();
    });
  }

  void _resetCrop() {
    _turns = 0;
    _crop = const Rect.fromLTWH(0, 0, 1, 1);
  }

  Future<void> _next() async {
    if (_photos.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final baked = await bakeImage(_photos[_index], quarterTurns: _turns, crop: _crop);
      final photos = [..._photos];
      photos[_index] = baked;
      ref.read(sessionProvider.notifier).setPhotos(photos, index: _index);
      if (!mounted) return;
      context.push('/compose');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('选择照片')),
      body: _photos.isEmpty ? _empty() : _editor(),
    );
  }

  Widget _empty() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Spacer(),
          const Icon(Icons.photo_outlined, size: 64, color: AppTheme.primary),
          const SizedBox(height: 12),
          const Text('先放进一张照片', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('可以拍、可以从相册选多张，也可以先用示例图试试。', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted, height: 1.5)),
          const Spacer(),
          FilledButton.icon(onPressed: () => _pick(ImageSource.camera), icon: const Icon(Icons.photo_camera_outlined), label: const Text('打开相机')),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('从相册选择')),
          TextButton(onPressed: _sample, child: const Text('试用示例照片')),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _editor() {
    final bytes = _photos[_index];
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return GestureDetector(
                  onPanStart: (details) {
                    final box = context.findRenderObject() as RenderBox;
                    final local = box.globalToLocal(details.globalPosition);
                    final handle = Offset(_crop.right * box.size.width, _crop.bottom * box.size.height);
                    _resize = (local - handle).distance < 36;
                  },
                  onPanUpdate: (details) {
                    final box = context.findRenderObject() as RenderBox;
                    final dx = details.delta.dx / box.size.width;
                    final dy = details.delta.dy / box.size.height;
                    setState(() {
                      if (_resize) {
                        _crop = Rect.fromLTWH(_crop.left, _crop.top, (_crop.width + dx).clamp(0.25, 1 - _crop.left), (_crop.height + dy).clamp(0.25, 1 - _crop.top));
                      } else {
                        final left = (_crop.left + dx).clamp(0.0, 1 - _crop.width);
                        final top = (_crop.top + dy).clamp(0.0, 1 - _crop.height);
                        _crop = Rect.fromLTWH(left, top, _crop.width, _crop.height);
                      }
                    });
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.rotate(angle: _turns * math.pi / 2, child: Image.memory(bytes, fit: BoxFit.contain)),
                          CustomPaint(painter: _CropPainter(_crop)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        SizedBox(
          height: 84,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: _photos.length + 1,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              if (index == _photos.length) {
                return IconButton.filledTonal(onPressed: () => _pick(ImageSource.gallery), icon: const Icon(Icons.add));
              }
              return GestureDetector(
                onTap: () => setState(() {
                  _index = index;
                  _resetCrop();
                }),
                child: Container(
                  width: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: index == _index ? AppTheme.primary : Colors.transparent, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Transform.rotate(angle: index == _index ? _turns * math.pi / 2 : 0, child: Image.memory(_photos[index], fit: BoxFit.cover)),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Row(
            children: [
              IconButton(onPressed: () => setState(() => _turns = (_turns + 1) % 4), icon: const Icon(Icons.rotate_right)),
              TextButton(onPressed: () => setState(_resetCrop), child: const Text('重置')),
              const Spacer(),
              FilledButton(onPressed: _busy ? null : _next, child: Text(_busy ? '处理中' : '下一步')),
            ],
          ),
        ),
      ],
    );
  }
}

class _CropPainter extends CustomPainter {
  _CropPainter(this.crop);
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(crop.left * size.width, crop.top * size.height, crop.width * size.width, crop.height * size.height);
    final overlay = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16)))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(overlay, Paint()..color = const Color(0x662C2825));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(16)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    canvas.drawCircle(rect.bottomRight, 8, Paint()..color = AppTheme.primary);
  }

  @override
  bool shouldRepaint(covariant _CropPainter oldDelegate) => oldDelegate.crop != crop;
}
