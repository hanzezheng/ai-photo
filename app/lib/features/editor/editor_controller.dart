import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../domain/catalog.dart';
import '../../domain/editor_document.dart';
import '../../domain/editor_history.dart';

class EditorController extends ChangeNotifier {
  EditorController(EditorDocument initial) : document = EditorDocument.decode(initial.snapshot);

  EditorDocument document;
  String? selectedId;
  final HistoryStack history = HistoryStack();
  bool _stroke = false;
  int _serial = 1;

  bool get canUndo => history.canUndo;
  bool get canRedo => history.canRedo;

  EditorLayer? get selected => selectedId == null ? null : document.layer(selectedId!);

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  void undo() {
    final raw = history.undo(document.snapshot);
    if (raw != null) _restore(raw);
  }

  void redo() {
    final raw = history.redo(document.snapshot);
    if (raw != null) _restore(raw);
  }

  void beginStroke() {
    if (_stroke) return;
    history.push(document.snapshot);
    _stroke = true;
  }

  void stroke(void Function(EditorDocument document) change) {
    change(document);
    notifyListeners();
  }

  void endStroke() => _stroke = false;

  void mutate(void Function(EditorDocument document) change) {
    history.push(document.snapshot);
    _stroke = false;
    change(document);
    notifyListeners();
  }

  void addText() {
    mutate((doc) {
      final id = _nextId('text');
      doc.layers.add(EditorLayer(id: id, type: LayerType.text, x: 0.16, y: 0.42, w: 0.68, h: 0.12, z: doc.nextZ, props: {
        'text': '写点什么',
        'fontScale': 0.056,
        'color': '#2C2825',
        'fontWeight': 'bold',
        'align': 'center',
        'fontFamily': 'sans',
      }));
      selectedId = id;
    });
  }

  void addSticker(String kind) {
    mutate((doc) {
      final id = _nextId('sticker');
      doc.layers.add(EditorLayer(
        id: id,
        type: LayerType.sticker,
        x: 0.68,
        y: 0.08,
        w: 0.18,
        h: 0.14,
        z: doc.nextZ,
        rotation: -0.12,
        props: {'kind': kind, 'color': '#E07A5F'},
      ));
      selectedId = id;
    });
  }

  void deleteSelected() {
    final id = selectedId;
    if (id == null) return;
    mutate((doc) {
      doc.layers.removeWhere((layer) => layer.id == id);
      selectedId = null;
    });
  }

  void bringForward() => _moveZ(1);
  void sendBackward() => _moveZ(-1);

  void setText(String value) {
    final layer = selected;
    if (layer == null || layer.type != LayerType.text) return;
    if (!_stroke) beginStroke();
    layer.props['text'] = value;
    notifyListeners();
  }

  void setTextProp(String key, Object value) {
    final layer = selected;
    if (layer == null || layer.type != LayerType.text) return;
    mutate((_) => layer.props[key] = value);
  }

  void setBackground(BackgroundSpec background) {
    mutate((doc) => doc.background = background);
  }

  void replaceDocument(EditorDocument next) {
    mutate((_) {
      document = EditorDocument.decode(next.snapshot);
      selectedId = null;
    });
  }

  void applyTemplate(DesignTemplate template) {
    mutate((doc) {
      doc.style = template.style;
      doc.background = BackgroundSpec(
        type: template.style == 'minimal' ? 'solid' : 'gradient',
        colors: [...template.background],
        angle: 152,
      );
      final family = switch (template.style) {
        'magazine' => 'serif',
        'cute' => 'rounded',
        _ => 'sans',
      };
      for (final layer in doc.layers.where((item) => item.type == LayerType.text)) {
        layer.props['fontFamily'] = family;
      }
      final stickers = doc.layers.where((item) => item.type == LayerType.sticker).toList();
      if (stickers.isEmpty) {
        for (var i = 0; i < template.stickers.length && i < 2; i++) {
          doc.layers.add(EditorLayer(
            id: _nextId('sticker'),
            type: LayerType.sticker,
            x: 0.08 + i * 0.2,
            y: 0.06,
            w: 0.16,
            h: 0.12,
            z: doc.nextZ,
            props: {'kind': template.stickers[i], 'color': template.background.last},
          ));
        }
      } else {
        for (var i = 0; i < stickers.length && i < template.stickers.length; i++) {
          stickers[i].props['kind'] = template.stickers[i];
        }
      }
    });
  }

  void applyTransform({
    required EditorLayer base,
    required double scale,
    required double rotation,
    required Offset delta,
    required Size size,
  }) {
    final layer = document.layer(base.id);
    if (layer == null || layer.locked) return;
    final factor = scale.clamp(0.35, 4.0);
    final width = (base.w * factor).clamp(0.08, 1.4);
    final height = (base.h * factor).clamp(0.08, 1.4);
    final cx = base.x + base.w / 2 + delta.dx / size.width;
    final cy = base.y + base.h / 2 + delta.dy / size.height;
    layer.w = width;
    layer.h = height;
    layer.x = (cx - width / 2).clamp(-0.4, 1.1);
    layer.y = (cy - height / 2).clamp(-0.4, 1.1);
    layer.rotation = base.rotation + rotation;
    notifyListeners();
  }

  void _moveZ(int direction) {
    final id = selectedId;
    if (id == null) return;
    mutate((doc) {
      final sorted = [...doc.layers]..sort((a, b) => a.z.compareTo(b.z));
      final index = sorted.indexWhere((layer) => layer.id == id);
      final target = index + direction;
      if (index < 0 || target < 0 || target >= sorted.length) return;
      final current = sorted[index].z;
      sorted[index].z = sorted[target].z;
      sorted[target].z = current;
      if (sorted[index].z == sorted[target].z) {
        sorted[index].z = current + direction;
      }
    });
  }

  String _nextId(String prefix) => '$prefix-${_serial++}';

  void _restore(String raw) {
    document = EditorDocument.decode(raw);
    if (selectedId != null && document.layer(selectedId!) == null) selectedId = null;
    notifyListeners();
  }
}
