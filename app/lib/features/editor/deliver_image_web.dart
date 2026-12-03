import 'dart:convert';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<String> deliverImage(Uint8List bytes, String filename) async {
  final anchor = web.HTMLAnchorElement()
    ..href = 'data:image/png;base64,${base64Encode(bytes)}'
    ..download = filename
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  return '已开始下载 $filename';
}
