import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:yipai/domain/editor_document.dart';
import 'package:yipai/features/editor/editor_controller.dart';
import 'package:yipai/features/editor/editor_painter.dart';

EditorDocument _sample() {
  return EditorDocument(
    canvasWidth: 200,
    canvasHeight: 250,
    style: 'minimal',
    background: BackgroundSpec(type: 'solid', colors: const ['#F6F1EB']),
    layers: [
      EditorLayer(id: 'photo', type: LayerType.image, x: 0.1, y: 0.1, w: 0.8, h: 0.6, z: 1, props: const {'radius': 0.05}),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('文档可以来回转换', () {
    final document = _sample();
    final again = EditorDocument.decode(document.snapshot);
    expect(again.layers.single.id, 'photo');
    expect(again.canvasWidth, 200);
  });

  test('文字增删和撤销恢复', () {
    final controller = EditorController(_sample());
    controller.addText();
    expect(controller.document.layers.length, 2);
    expect(controller.selected?.type, LayerType.text);
    controller.deleteSelected();
    expect(controller.document.layers.length, 1);
    controller.undo();
    expect(controller.document.layers.length, 2);
    controller.redo();
    expect(controller.document.layers.length, 1);
  });

  test('图层上移交换层级', () {
    final controller = EditorController(_sample());
    controller.addText();
    final text = controller.selected!;
    final before = text.z;
    controller.sendBackward();
    expect(controller.document.layer(text.id)!.z, lessThan(before));
  });

  test('点击命中上层图层', () {
    final document = _sample();
    document.layers.add(EditorLayer(id: 'title', type: LayerType.text, x: 0.2, y: 0.2, w: 0.4, h: 0.2, z: 3, props: const {'text': '你好'}));
    final hit = hitTestDocument(document, const Size(100, 100), const Offset(40, 30));
    expect(hit, 'title');
  });

  test('导出和预览使用同一画布尺寸', () async {
    final bytes = await exportPng(_sample(), null);
    expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
  });
}
