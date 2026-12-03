import '../domain/editor_document.dart';

EditorDocument offlineDocument(String style) {
  final cute = style == 'cute';
  final magazine = style == 'magazine';
  final photo = magazine ? (x: 0.0, y: 0.0, w: 1.0, h: 0.76) : (cute ? (x: 0.1, y: 0.08, w: 0.8, h: 0.6) : (x: 0.08, y: 0.06, w: 0.84, h: 0.64));
  final layers = <EditorLayer>[
    EditorLayer(id: '$style-photo', type: LayerType.image, x: photo.x, y: photo.y, w: photo.w, h: photo.h, z: 1, props: {'source': 'primary', 'radius': cute ? 0.14 : 0.04}),
    EditorLayer(
      id: '$style-title',
      type: LayerType.text,
      x: 0.08,
      y: magazine ? 0.8 : (cute ? 0.72 : 0.75),
      w: 0.84,
      h: 0.1,
      z: 5,
      props: {
        'text': magazine ? 'DAILY' : (cute ? '小日子' : '平常的一天'),
        'fontScale': magazine ? 0.062 : 0.052,
        'color': magazine ? '#FFF8F3' : '#2C2825',
        'fontWeight': 'bold',
        'align': cute ? 'center' : 'left',
        'fontFamily': magazine ? 'serif' : (cute ? 'rounded' : 'sans'),
      },
    ),
    EditorLayer(
      id: '$style-subtitle',
      type: LayerType.text,
      x: 0.08,
      y: magazine ? 0.9 : 0.86,
      w: 0.84,
      h: 0.07,
      z: 4,
      props: {
        'text': '离线版式，连上服务后会按照片重排',
        'fontScale': 0.028,
        'color': magazine ? '#FFF8F3' : '#8C837A',
        'fontWeight': 'regular',
        'align': cute ? 'center' : 'left',
        'fontFamily': 'sans',
      },
    ),
  ];
  if (magazine) {
    layers.add(EditorLayer(id: '$style-bar', type: LayerType.decoration, x: 0, y: 0.76, w: 1, h: 0.24, z: 3, props: {'kind': 'bar', 'color': '#241C1A'}));
  }
  if (cute) {
    layers.add(EditorLayer(id: '$style-sticker-1', type: LayerType.sticker, x: 0.74, y: 0.05, w: 0.16, h: 0.12, z: 6, rotation: -0.18, props: {'kind': 'sparkle', 'color': '#E07A5F'}));
  }
  return EditorDocument(
    canvasWidth: 1080,
    canvasHeight: magazine ? 1440 : 1350,
    style: style,
    background: BackgroundSpec(
      type: style == 'minimal' ? 'solid' : 'gradient',
      colors: magazine ? const ['#241C1A', '#E07A5F'] : (cute ? const ['#FFF1E4', '#F3C7A8'] : const ['#F6F1EB']),
      angle: 152,
    ),
    layers: layers,
  );
}

List<EditorDocument> offlineSchemes() => [offlineDocument('minimal'), offlineDocument('cute'), offlineDocument('magazine')];
