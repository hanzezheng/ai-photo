import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/catalog.dart';
import '../../state/app_state.dart';

class TemplatesPage extends ConsumerStatefulWidget {
  const TemplatesPage({super.key});

  @override
  ConsumerState<TemplatesPage> createState() => _TemplatesPageState();
}

class _TemplatesPageState extends ConsumerState<TemplatesPage> {
  String _category = 'travel';
  var _loaded = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      await ref.read(accountProvider.notifier).ensureGuest();
      final rows = await ref.read(apiProvider).templates();
      final templates = rows.map((item) => DesignTemplate.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      final favorites = templates.where((item) => rows.any((raw) => raw['id'] == item.id && raw['favorite'] == true)).map((item) => item.id).toSet();
      await ref.read(libraryProvider.notifier).setTemplates(templates, favorites);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final items = library.templates.where((item) => item.category == _category).toList();
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('模板', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('选一个气氛，照片放进去就能用。', style: TextStyle(color: AppTheme.muted)),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final category in categoryOrder)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(categoryLabels[category] ?? category),
                      selected: _category == category,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final template = items[index];
                final loved = library.favorites.contains(template.id);
                return GestureDetector(
                  onTap: () => _preview(template),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: template.background.map(_color).toList()),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Align(
                          alignment: Alignment.topRight,
                          child: IconButton(
                            onPressed: () => ref.read(libraryProvider.notifier).toggleFavorite(template.id),
                            icon: Icon(loved ? Icons.favorite : Icons.favorite_border, color: AppTheme.primary),
                          ),
                        ),
                        const Spacer(),
                        Text(template.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(template.blurb, maxLines: 2, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
                      ],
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

  void _preview(DesignTemplate template) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppTheme.cream,
      builder: (context) => SizedBox(
        width: double.infinity,
        child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(template.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('${categoryLabels[template.category]} · ${styleLabels[template.style]}', style: const TextStyle(color: AppTheme.muted)),
            const SizedBox(height: 8),
            Text(template.blurb),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () {
                ref.read(sessionProvider.notifier).setTemplate(template.id);
                Navigator.pop(context);
                context.push('/picker');
              },
              child: const Text('使用这个模板'),
            ),
          ],
        ),
      ),
      ),
    );
  }

  Color _color(String hex) {
    final value = int.tryParse(hex.replaceAll('#', ''), radix: 16) ?? 0xF6F1EB;
    return Color(0xFF000000 | value);
  }
}
