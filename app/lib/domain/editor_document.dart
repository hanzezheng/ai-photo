import 'dart:convert';

enum LayerType { image, text, sticker, decoration }

LayerType layerTypeFrom(String raw) {
  return LayerType.values.firstWhere((item) => item.name == raw, orElse: () => LayerType.decoration);
}

class EditorLayer {
  EditorLayer({
    required this.id,
    required this.type,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.rotation = 0,
    this.z = 0,
    this.locked = false,
    Map<String, dynamic>? props,
  }) : props = props ?? <String, dynamic>{};

  final String id;
  final LayerType type;
  double x;
  double y;
  double w;
  double h;
  double rotation;
  int z;
  bool locked;
  final Map<String, dynamic> props;

  String get text => props['text']?.toString() ?? '';

  EditorLayer copy() => EditorLayer.fromJson(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'rotation': rotation,
        'z': z,
        'locked': locked,
        'props': props,
      };

  factory EditorLayer.fromJson(Map<String, dynamic> json) {
    return EditorLayer(
      id: json['id'].toString(),
      type: layerTypeFrom(json['type'].toString()),
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      w: (json['w'] as num).toDouble(),
      h: (json['h'] as num).toDouble(),
      rotation: (json['rotation'] as num?)?.toDouble() ?? 0,
      z: (json['z'] as num?)?.toInt() ?? 0,
      locked: json['locked'] == true,
      props: Map<String, dynamic>.from(json['props'] as Map? ?? const {}),
    );
  }
}

class BackgroundSpec {
  BackgroundSpec({required this.type, required this.colors, this.angle = 0});

  String type;
  List<String> colors;
  double angle;

  Map<String, dynamic> toJson() => {'type': type, 'colors': colors, 'angle': angle};

  factory BackgroundSpec.fromJson(Map<String, dynamic> json) {
    return BackgroundSpec(
      type: json['type']?.toString() ?? 'solid',
      colors: (json['colors'] as List?)?.map((item) => item.toString()).toList() ?? const ['#F6F1EB'],
      angle: (json['angle'] as num?)?.toDouble() ?? 0,
    );
  }
}

class EditorDocument {
  EditorDocument({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.style,
    required this.background,
    required this.layers,
  });

  int canvasWidth;
  int canvasHeight;
  String style;
  BackgroundSpec background;
  List<EditorLayer> layers;

  String get snapshot => jsonEncode(toJson());

  EditorLayer? layer(String id) {
    for (final item in layers) {
      if (item.id == id) return item;
    }
    return null;
  }

  int get nextZ => layers.isEmpty ? 1 : layers.map((item) => item.z).reduce((a, b) => a > b ? a : b) + 1;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'style': style,
        'canvas': {'width': canvasWidth, 'height': canvasHeight},
        'background': background.toJson(),
        'layers': layers.map((item) => item.toJson()).toList(),
      };

  factory EditorDocument.fromJson(Map<String, dynamic> json) {
    final canvas = Map<String, dynamic>.from(json['canvas'] as Map? ?? const {});
    return EditorDocument(
      canvasWidth: (canvas['width'] as num?)?.toInt() ?? 1080,
      canvasHeight: (canvas['height'] as num?)?.toInt() ?? 1350,
      style: json['style']?.toString() ?? 'minimal',
      background: BackgroundSpec.fromJson(Map<String, dynamic>.from(json['background'] as Map? ?? const {})),
      layers: (json['layers'] as List? ?? const [])
          .map((item) => EditorLayer.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList(),
    );
  }

  factory EditorDocument.decode(String raw) => EditorDocument.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
