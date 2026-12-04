import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/catalog.dart';
import '../../state/app_state.dart';
import '../library/open_artwork.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final artworks = ref.watch(libraryProvider).artworks;
    final templates = ref.watch(libraryProvider).templates.take(6).toList();
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Row(
            children: [
              const Text('一拍成图', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.4)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Text('额度 ${account.remaining}', style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primary)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text('拍一张照片，做成一张好看的图片', style: TextStyle(color: AppTheme.muted, fontSize: 14)),
          const SizedBox(height: 18),
          const _Hero(),
          const SizedBox(height: 26),
          const _SectionTitle('热门模板'),
          const SizedBox(height: 12),
          SizedBox(
            height: 168,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: templates.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final template = templates[index];
                return GestureDetector(
                  onTap: () {
                    ref.read(sessionProvider.notifier).setTemplate(template.id);
                    context.push('/picker');
                  },
                  child: Container(
                    width: 138,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: template.background.map(_color).toList()),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(categoryLabels[template.category] ?? '', style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
                        const Spacer(),
                        Text(template.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(styleLabels[template.style] ?? '', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 26),
          const _SectionTitle('最近作品'),
          const SizedBox(height: 12),
          if (artworks.isEmpty)
            const SoftCard(
              child: Text('还没有作品。拍一张，或者从相册挑一张，就能开始。', style: TextStyle(color: AppTheme.muted, height: 1.5)),
            )
          else
            SizedBox(
              height: 150,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: artworks.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) {
                  final artwork = artworks[index];
                  return GestureDetector(
                    onTap: () => openArtwork(context, ref, artwork),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: AspectRatio(
                        aspectRatio: 0.8,
                        child: artwork.previewBase64.isEmpty
                            ? Container(color: AppTheme.apricot, alignment: Alignment.center, child: Text(artwork.title))
                            : Image.memory(
                                Uri.parse('data:image/png;base64,${artwork.previewBase64}').data!.contentAsBytes(),
                                fit: BoxFit.cover,
                              ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Color _color(String hex) {
    final value = int.tryParse(hex.replaceAll('#', ''), radix: 16) ?? 0xF6F1EB;
    return Color(0xFF000000 | value);
  }
}

class _Hero extends ConsumerWidget {
  const _Hero();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF8D7C4), Color(0xFFF6F1EB), Color(0xFFE7F0EA)]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('今天想做成什么样？', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          const Text('AI 会看懂照片，再配上文字、贴纸和版式。', style: TextStyle(color: AppTheme.muted, height: 1.4)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: FilledButton.icon(key: const Key('home-camera'), onPressed: () => context.push('/picker?camera=1'), icon: const Icon(Icons.photo_camera_outlined), label: const Text('拍照'))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(key: const Key('home-album'), onPressed: () => context.push('/picker'), icon: const Icon(Icons.photo_library_outlined), label: const Text('相册'))),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => context.go('/templates'), child: const Text('从模板开始')),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800));
}
