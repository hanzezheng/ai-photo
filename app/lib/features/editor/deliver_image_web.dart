import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<String> deliverImage(Uint8List bytes, String filename) async {
  try {
    final file = web.File(
      <web.BlobPart>[bytes.toJS].toJS,
      filename,
      web.FilePropertyBag(type: 'image/png'),
    );
    final data = web.ShareData(files: [file].toJS, title: '一拍成图', text: '一张刚刚做好的图片');
    if (web.window.navigator.canShare(data)) {
      await web.window.navigator.share(data).toDart;
      return '已打开系统分享';
    }
  } catch (_) {}

  final anchor = web.HTMLAnchorElement()
    ..href = 'data:image/png;base64,${base64Encode(bytes)}'
    ..download = filename
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  return '已开始下载 $filename';
}
