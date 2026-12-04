import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/catalog.dart';
import '../../domain/editor_document.dart';
import '../../features/picker/image_ops.dart';
import '../../state/app_state.dart';
import 'deliver_image.dart';
import 'editor_controller.dart';
import 'editor_painter.dart';

class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key});

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  EditorController? _controller;
  ui.Image? _photo;
  Uint8List? _photoBytes;
  String? _projectId;
  String? _imageId;
  String? _taskId;
  var _exporting = false;
  Offset? _startFocal;
  EditorLayer? _base;
  var _moved = false;

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    final document = session.editing;
    if (document != null) {
      _controller = EditorController(document)..addListener(() => setState(() {}));
      _photoBytes = session.editingPhoto;
      _projectId = session.projectId;
      _imageId = session.imageId;
      _taskId = session.taskId;
      if (_photoBytes != null) {
        decodeUiImage(_photoBytes!).then((image) {
          if (mounted) setState(() => _photo = image);
        });
      }
    }
  }

  @override
  void dispose() {
    _photo?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    final controller = _controller;
    if (controller == null || _exporting) return;
    setState(() => _exporting = true);
    try {
      final png = await exportPng(controller.document, _photo);
      final filename = 'yipai-${DateTime.now().millisecondsSinceEpoch}.png';
      final where = await deliverImage(png, filename);
      final titleLayer = controller.document.layers.where((layer) => layer.type == LayerType.text).firstOrNull;
      final id = _projectId ?? const Uuid().v4();
      _projectId = id;
      final title = titleLayer?.text ?? '未命名作品';
      await ref.read(libraryProvider.notifier).addArtwork(
            Artwork(
              id: id,
              title: title,
              style: controller.document.style,
              createdAt: DateTime.now().toIso8601String(),
              previewBase64: base64Encode(png),
              documentJson: controller.document.snapshot,
              photoBase64: _photoBytes == null ? null : base64Encode(_photoBytes!),
              sourceImageId: _imageId,
              taskId: _taskId,
            ),
          );
      try {
        final api = ref.read(apiProvider);
        await ref.read(accountProvider.notifier).ensureGuest();
        await api.saveProject(id: id, title: title, document: controller.document.toJson(), style: controller.document.style, imageId: _imageId, taskId: _taskId);
        await api.recordExport(id, controller.document.canvasWidth, controller.document.canvasHeight);
      } catch (_) {}
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出。$where')));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _replacePhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 92);
    if (file == null) return;
    final bytes = await downscale(await file.readAsBytes());
    final image = await decodeUiImage(bytes);
    setState(() {
      _photo?.dispose();
      _photo = image;
      _photoBytes = bytes;
    });
    try {
      await ref.read(accountProvider.notifier).ensureGuest();
      _imageId = await ref.read(apiProvider).upload(bytes);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('没有可编辑的方案')));
    }
    final selected = controller.selected;
    return Scaffold(
      appBar: AppBar(
        title: Text(styleLabels[controller.document.style] ?? '编辑'),
        leading: IconButton(onPressed: () => context.pop(), icon: const Icon(Icons.close)),
        actions: [
          IconButton(onPressed: controller.canUndo ? controller.undo : null, icon: const Icon(Icons.undo)),
          IconButton(onPressed: controller.canRedo ? controller.redo : null, icon: const Icon(Icons.redo)),
          IconButton(onPressed: _exporting ? null : _export, icon: const Icon(Icons.ios_share)),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 24, offset: Offset(0, 12))]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: AspectRatio(
                      aspectRatio: controller.document.canvasWidth / controller.document.canvasHeight,
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final size = Size(constraints.maxWidth, constraints.maxHeight);
                          return GestureDetector(
                            onScaleStart: (details) {
                              final id = hitTestDocument(controller.document, size, details.localFocalPoint);
                              controller.select(id);
                              _base = id == null ? null : controller.document.layer(id)?.copy();
                              _startFocal = details.localFocalPoint;
                              _moved = false;
                            },
                            onScaleUpdate: (details) {
                              final base = _base;
                              final start = _startFocal;
                              if (base == null || start == null) return;
                              final moved = (details.localFocalPoint - start).distance > 3 || (details.scale - 1).abs() > 0.03 || details.rotation.abs() > 0.03;
                              if (!_moved && moved) {
                                controller.beginStroke();
                                _moved = true;
                              }
                              if (!_moved) return;
                              controller.applyTransform(base: base, scale: details.scale, rotation: details.rotation, delta: details.localFocalPoint - start, size: size);
                            },
                            onScaleEnd: (_) {
                              controller.endStroke();
                              _base = null;
                            },
                            child: CustomPaint(painter: _LivePainter(controller.document, _photo, controller.selectedId), child: const SizedBox.expand()),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (selected != null) _SelectionBar(controller: controller, onReplace: selected.type == LayerType.image ? _replacePhoto : null),
          if (selected?.type == LayerType.text) _TextBar(controller: controller),
          _Dock(controller: controller),
        ],
      ),
    );
  }
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.document, this.photo, this.selectedId);
  final EditorDocument document;
  final ui.Image? photo;
  final String? selectedId;

  @override
  void paint(Canvas canvas, Size size) => paintDocument(canvas, size, document, photo, selectedId: selectedId);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({required this.controller, this.onReplace});
  final EditorController controller;
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          TextButton(onPressed: controller.deleteSelected, child: const Text('删除')),
          TextButton(onPressed: controller.bringForward, child: const Text('上移')),
          TextButton(onPressed: controller.sendBackward, child: const Text('下移')),
          if (onReplace != null) TextButton(onPressed: onReplace, child: const Text('替换')),
        ],
      ),
    );
  }
}

class _TextBar extends StatefulWidget {
  const _TextBar({required this.controller});
  final EditorController controller;

  @override
  State<_TextBar> createState() => _TextBarState();
}

class _TextBarState extends State<_TextBar> {
  late final TextEditingController _text = TextEditingController(text: widget.controller.selected?.text ?? '');

  @override
  void didUpdateWidget(covariant _TextBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final value = widget.controller.selected?.text ?? '';
    if (value != _text.text && widget.controller.selectedId != oldWidget.controller.selectedId) {
      _text.text = value;
    }
  }

  @override
  void dispose() {
    widget.controller.endStroke();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layer = widget.controller.selected;
    final scale = (layer?.props['fontScale'] as num?)?.toDouble() ?? 0.05;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          TextField(
            controller: _text,
            decoration: const InputDecoration(hintText: '输入文字', filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide.none)),
            onChanged: widget.controller.setText,
          ),
          Row(
            children: [
              const Text('字号', style: TextStyle(color: AppTheme.muted)),
              Expanded(
                child: Slider(
                  value: scale.clamp(0.03, 0.12),
                  min: 0.03,
                  max: 0.12,
                  onChanged: (value) => widget.controller.setTextProp('fontScale', value),
                ),
              ),
              for (final color in const ['#2C2825', '#FFFFFF', '#E07A5F', '#7D9B8A', '#C4624A'])
                GestureDetector(
                  onTap: () => widget.controller.setTextProp('color', color),
                  child: Container(width: 22, height: 22, margin: const EdgeInsets.only(left: 6), decoration: BoxDecoration(color: colorFromHex(color), shape: BoxShape.circle, border: Border.all(color: AppTheme.line))),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock({required this.controller});
  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _Tool(icon: Icons.title, label: '文字', onTap: controller.addText),
            _Tool(icon: Icons.emoji_emotions_outlined, label: '贴纸', onTap: () => _stickers(context)),
            _Tool(icon: Icons.gradient, label: '背景', onTap: () => _backgrounds(context)),
            _Tool(icon: Icons.layers_outlined, label: '图层', onTap: () => _layers(context)),
            _Tool(icon: Icons.dashboard_customize_outlined, label: '模板', onTap: () => _templates(context)),
          ],
        ),
      ),
    );
  }

  void _stickers(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cream,
      builder: (context) => SizedBox(width: double.infinity, child: GridView.count(
        padding: const EdgeInsets.all(20),
        crossAxisCount: 4,
        shrinkWrap: true,
        children: [
          for (final kind in stickerKinds)
            InkWell(
              onTap: () {
                controller.addSticker(kind);
                Navigator.pop(context);
              },
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 36, height: 36, child: CustomPaint(painter: StickerThumbPainter(kind))),
                  const SizedBox(height: 4),
                  Text(_stickerName(kind), style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
        ],
      ),
      ),
    );
  }

  void _backgrounds(BuildContext context) {
    const presets = [
      ['#F6F1EB'],
      ['#FFF1E4', '#F3C7A8'],
      ['#FDE8EF', '#F8C9D4'],
      ['#E7F0EA', '#F6F1EB'],
      ['#241C1A', '#E07A5F'],
      ['#1F1B19', '#F6F1EB'],
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cream,
      builder: (context) => SizedBox(
        width: double.infinity,
        height: 120,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(20),
          children: [
            for (final colors in presets)
              GestureDetector(
                onTap: () {
                  controller.setBackground(BackgroundSpec(type: colors.length == 1 ? 'solid' : 'gradient', colors: colors, angle: 152));
                  Navigator.pop(context);
                },
                child: Container(
                  width: 72,
                  margin: const EdgeInsets.only(right: 12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: colors.map(colorFromHex).toList())),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _layers(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cream,
      builder: (context) => SizedBox(
        width: double.infinity,
        child: ListView(
        shrinkWrap: true,
        children: [
          for (final layer in [...controller.document.layers]..sort((a, b) => b.z.compareTo(a.z)))
            ListTile(
              title: Text(_layerName(layer)),
              trailing: controller.selectedId == layer.id ? const Icon(Icons.check, color: AppTheme.primary) : null,
              onTap: () {
                controller.select(layer.id);
                Navigator.pop(context);
              },
            ),
        ],
      ),
      ),
    );
  }

  void _templates(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.cream,
      builder: (context) => SizedBox(
        width: double.infinity,
        child: ListView(
        shrinkWrap: true,
        children: [
          for (final template in localTemplates)
            ListTile(
              title: Text(template.name),
              subtitle: Text('${categoryLabels[template.category]} · ${styleLabels[template.style]}'),
              onTap: () {
                controller.applyTemplate(template);
                Navigator.pop(context);
              },
            ),
        ],
      ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), const SizedBox(height: 2), Text(label, style: const TextStyle(fontSize: 12))]),
      ),
    );
  }
}

String _layerName(EditorLayer layer) {
  return switch (layer.type) {
    LayerType.image => '照片',
    LayerType.text => layer.text,
    LayerType.sticker => '贴纸 ${_stickerName(layer.props['kind']?.toString() ?? '')}',
    LayerType.decoration => '装饰',
  };
}

String _stickerName(String kind) {
  return switch (kind) {
    'heart' => '爱心',
    'star' => '星星',
    'sparkle' => '闪光',
    'blossom' => '小花',
    'tape' => '胶带',
    'sun' => '太阳',
    'moon' => '月亮',
    'camera' => '相机',
    _ => kind,
  };
}
