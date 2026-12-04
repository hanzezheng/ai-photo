import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;

import '../../core/theme/app_theme.dart';
import '../../data/api_client.dart';
import '../../data/offline_layout.dart';
import '../../domain/catalog.dart';
import '../../domain/editor_document.dart';
import '../../features/editor/editor_painter.dart';
import '../../features/picker/image_ops.dart';
import '../../state/app_state.dart';

class ComposePage extends ConsumerStatefulWidget {
  const ComposePage({super.key});

  @override
  ConsumerState<ComposePage> createState() => _ComposePageState();
}

class _ComposePageState extends ConsumerState<ComposePage> {
  ui.Image? _photo;
  var _loading = true;
  var _index = 0;
  var _progress = 0;
  var _step = '正在上传照片';
  String? _error;
  String? _category;

  @override
  void initState() {
    super.initState();
    Future.microtask(_start);
  }

  Future<void> _start({String? category}) async {
    final session = ref.read(sessionProvider);
    final bytes = session.primary;
    if (bytes == null) {
      setState(() {
        _loading = false;
        _error = '还没有照片';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _progress = 0;
      _step = '正在上传照片';
      if (category != null) _category = category;
    });
    _photo?.dispose();
    _photo = await decodeUiImage(bytes);
    try {
      await ref.read(accountProvider.notifier).ensureGuest();
      try {
        await _compose(bytes, session.templateId);
      } on ApiException catch (error) {
        if (error.status != 401) rethrow;
        final stale = ref.read(accountProvider).token;
        if (stale != null) await ref.read(accountProvider.notifier).clearExpiredToken(stale);
        await ref.read(accountProvider.notifier).ensureGuest();
        await _compose(bytes, session.templateId);
      }
    } on ApiException catch (error) {
      if (error.status >= 500) {
        _useOffline(error.message);
      } else {
        _error = error.message;
      }
    } catch (error) {
      if (_isOfflineFailure(error)) {
        _useOffline(error.toString());
      } else {
        _error = error.toString();
      }
    }
    if (mounted) {
      setState(() {
        _loading = false;
        _index = 0;
      });
    }
  }

  Future<void> _compose(Uint8List bytes, String? templateId) async {
    final api = ref.read(apiProvider);
    final imageId = await api.upload(bytes);
    var task = await api.createTask(imageId, category: _category, templateId: templateId);
    var spins = 0;
    while ((task['status'] == 'pending' || task['status'] == 'running') && spins < 60) {
      if (mounted) {
        setState(() {
          _progress = (task['progress'] as num?)?.round() ?? _progress;
          _step = _stepLabel(_progress);
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      task = await api.getTask(task['id'].toString());
      spins += 1;
    }
    if (task['status'] != 'succeeded') {
      throw Exception(task['error']?.toString() ?? '配图失败');
    }
    final schemes = (task['schemes'] as List).map((item) => EditorDocument.fromJson(Map<String, dynamic>.from(item as Map))).toList();
    ref.read(sessionProvider.notifier).setResult(
          analysis: Map<String, dynamic>.from(task['analysis'] as Map),
          schemes: schemes,
          taskId: task['id'].toString(),
          imageId: imageId,
        );
    final analysis = task['analysis'] as Map;
    final label = categoryLabels[analysis['category']] ?? '配图';
    await ref.read(libraryProvider.notifier).remember('完成一次配图', '$label · ${schemes.length} 个方案', id: task['id'].toString());
    await ref.read(accountProvider.notifier).refresh();
  }

  void _useOffline(String message) {
    ref.read(sessionProvider.notifier).setResult(
          analysis: null,
          schemes: offlineSchemes(),
          notice: '配图服务暂不可用，先给你三个离线版式。',
        );
    _error = message;
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final schemes = session.schemes;
    final analysis = session.analysis;
    return Scaffold(
      appBar: AppBar(title: const Text('AI 配图')),
      body: _loading
          ? _Loading(step: _step, progress: _progress)
          : schemes.isEmpty
              ? Center(child: Text(_error ?? '没有方案'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                  children: [
                    if (_error != null && session.notice == null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(_error!, style: const TextStyle(color: AppTheme.primary, height: 1.4)),
                      ),
                    if (session.primary != null) _Original(bytes: session.primary!),
                    const SizedBox(height: 16),
                    _AnalysisCard(analysis: analysis, notice: session.notice, category: _category ?? analysis?['category']?.toString(), onCategory: (value) => _start(category: value)),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        for (var i = 0; i < schemes.length; i++)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : 6),
                              child: ChoiceChip(
                                label: Text(styleLabels[schemes[i].style] ?? schemes[i].style),
                                selected: _index == i,
                                onSelected: (_) {
                                  setState(() => _index = i);
                                  ref.read(sessionProvider.notifier).selectScheme(i);
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SoftCard(
                      padding: const EdgeInsets.all(12),
                      child: StillCanvas(document: schemes[_index], photo: _photo),
                    ),
                    const SizedBox(height: 12),
                    _Suggestions(document: schemes[_index]),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        ref.read(sessionProvider.notifier).edit(schemes[_index]);
                        context.push('/editor');
                      },
                      child: const Text('用这个方案编辑'),
                    ),
                    TextButton(onPressed: () => _start(), child: const Text('重新生成')),
                  ],
                ),
    );
  }
}

bool _isOfflineFailure(Object error) => error is TimeoutException || error is http.ClientException;

String _stepLabel(int progress) {
  if (progress >= 70) return '正在排列文字和贴纸';
  if (progress >= 15) return '正在识别色彩和留白';
  return '正在上传照片';
}

class _Loading extends StatelessWidget {
  const _Loading({required this.step, required this.progress});

  final String step;
  final int progress;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: AppTheme.primary),
          const SizedBox(height: 18),
          Text(step, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(progress > 0 ? '$progress%' : '识别色彩和留白，再排出三种版式。', style: const TextStyle(color: AppTheme.muted)),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress == 0 ? null : progress / 100,
              minHeight: 6,
              color: AppTheme.primary,
              backgroundColor: AppTheme.apricot,
            ),
          ),
        ],
      ),
    );
  }
}

class _Original extends StatelessWidget {
  const _Original({required this.bytes});
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.memory(bytes, width: 72, height: 88, fit: BoxFit.cover)),
        const SizedBox(width: 12),
        const Expanded(child: Text('原图会保留。配图只是加上文字、贴纸和背景，不会重画这张照片。', style: TextStyle(height: 1.4))),
      ],
    );
  }
}

class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({required this.analysis, required this.notice, required this.category, required this.onCategory});

  final Map<String, dynamic>? analysis;
  final String? notice;
  final String? category;
  final ValueChanged<String> onCategory;

  @override
  Widget build(BuildContext context) {
    final colors = (analysis?['colors'] as List?)?.map((item) => item.toString()).take(5).toList() ?? const <String>[];
    final confidence = (analysis?['categoryConfidence'] as num?)?.toDouble();
    final source = analysis?['categorySource']?.toString();
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(notice ?? '识别结果', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          if (analysis != null) ...[
            Text('场景：${categoryLabels[analysis!['category']] ?? analysis!['category']}  ·  ${source == 'user' ? '你指定的' : '来自色彩和构图'}${confidence == null ? '' : ' ${(confidence * 100).round()}%'}'),
            const SizedBox(height: 4),
            Text('留白在${_side(analysis!['whitespace']?.toString())}，文字会避开主体。', style: const TextStyle(color: AppTheme.muted)),
            const SizedBox(height: 8),
            Row(children: [for (final color in colors) Container(width: 22, height: 22, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: colorFromHex(color), shape: BoxShape.circle, border: Border.all(color: Colors.white)))]),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final entry in categoryLabels.entries)
                ChoiceChip(label: Text(entry.value), selected: category == entry.key, onSelected: (_) => onCategory(entry.key)),
            ],
          ),
        ],
      ),
    );
  }

  String _side(String? value) {
    return switch (value) {
      'top' => '上方',
      'left' => '左侧',
      'right' => '右侧',
      _ => '下方',
    };
  }
}

class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.document});
  final EditorDocument document;

  @override
  Widget build(BuildContext context) {
    final stickers = document.layers.where((layer) => layer.type == LayerType.sticker).map((layer) => layer.props['kind']).join('、');
    final texts = document.layers.where((layer) => layer.type == LayerType.text).map((layer) => layer.text).join(' / ');
    return Text('推荐文字：$texts${stickers.isEmpty ? '' : '\n贴纸：$stickers'}', style: const TextStyle(color: AppTheme.muted, height: 1.4));
  }
}
