import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<String> deliverImage(Uint8List bytes, String filename) async {
  final directory = await getTemporaryDirectory();
  final file = File('${directory.path}/$filename');
  await file.writeAsBytes(bytes, flush: true);
  try {
    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png', name: filename)],
      text: '一张刚刚做好的图片',
    );
    return '已打开系统分享';
  } catch (_) {
    return file.path;
  }
}
