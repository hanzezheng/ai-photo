import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../domain/editor_document.dart';
import '../../state/app_state.dart';

Future<void> openArtwork(BuildContext context, WidgetRef ref, Artwork artwork) async {
  try {
    final document = EditorDocument.decode(artwork.documentJson);
    Uint8List? photo;
    if (artwork.photoBase64 != null && artwork.photoBase64!.isNotEmpty) {
      photo = base64Decode(artwork.photoBase64!);
    } else if (artwork.sourceImageId != null && artwork.sourceImageId!.isNotEmpty) {
      try {
        photo = await ref.read(apiProvider).imageContent(artwork.sourceImageId!);
      } catch (_) {}
    }
    ref.read(sessionProvider.notifier).openSaved(
          document,
          photo: photo,
          projectId: artwork.id,
          imageId: artwork.sourceImageId,
          taskId: artwork.taskId,
        );
    if (context.mounted) context.push('/editor');
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('这张作品打不开')));
    }
  }
}
