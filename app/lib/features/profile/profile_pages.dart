import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/catalog.dart';
import '../../domain/editor_document.dart';
import '../../state/app_state.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    final works = ref.watch(libraryProvider).artworks.length;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            children: [
              CircleAvatar(radius: 30, backgroundColor: AppTheme.apricot, child: Text(account.name.characters.first, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppTheme.ink))),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(account.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                  Text(account.guest ? '访客' : (account.email ?? '已登录'), style: const TextStyle(color: AppTheme.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          SoftCard(
            color: const Color(0xFFFFF1E8),
            child: Row(
              children: [
                const Expanded(child: Text('AI 创作额度', style: TextStyle(fontWeight: FontWeight.w800))),
                Text('${account.remaining} / ${account.total}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.primary)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Tile(icon: Icons.photo_album_outlined, title: '我的作品', detail: '$works 张', onTap: () => context.push('/works')),
          _Tile(icon: Icons.favorite_border, title: '我的收藏', onTap: () => context.push('/favorites')),
          _Tile(icon: Icons.history, title: '创作历史', onTap: () => context.push('/history')),
          _Tile(icon: Icons.workspace_premium_outlined, title: '会员中心', detail: '额度说明', onTap: () => context.push('/membership')),
          _Tile(icon: Icons.settings_outlined, title: '设置', onTap: () => context.push('/settings')),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.onTap, this.detail});
  final IconData icon;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SoftCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: ListTile(leading: Icon(icon), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), trailing: Text(detail ?? '', style: const TextStyle(color: AppTheme.muted)), onTap: onTap),
      ),
    );
  }
}

class WorksPage extends ConsumerWidget {
  const WorksPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artworks = ref.watch(libraryProvider).artworks;
    return Scaffold(
      appBar: AppBar(title: const Text('我的作品')),
      body: artworks.isEmpty
          ? const Center(child: Text('还没有保存的作品'))
          : GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78),
              itemCount: artworks.length,
              itemBuilder: (context, index) {
                final artwork = artworks[index];
                return GestureDetector(
                  onTap: () {
                    final document = EditorDocument.decode(artwork.documentJson);
                    Uint8List? photo;
                    if (artwork.photoBase64 != null && artwork.photoBase64!.isNotEmpty) {
                      photo = base64Decode(artwork.photoBase64!);
                    }
                    ref.read(sessionProvider.notifier).edit(document, photo: photo);
                    context.push('/editor');
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: artwork.previewBase64.isEmpty
                        ? Container(color: AppTheme.apricot, alignment: Alignment.bottomLeft, padding: const EdgeInsets.all(12), child: Text(artwork.title))
                        : Image.memory(base64Decode(artwork.previewBase64), fit: BoxFit.cover),
                  ),
                );
              },
            ),
    );
  }
}

class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(libraryProvider);
    final items = library.templates.where((item) => library.favorites.contains(item.id)).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('我的收藏')),
      body: items.isEmpty
          ? const Center(child: Text('还没有收藏的模板'))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final template in items)
                  SoftCard(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: ListTile(
                      title: Text(template.name),
                      subtitle: Text(categoryLabels[template.category] ?? ''),
                      trailing: const Icon(Icons.favorite, color: AppTheme.primary),
                      onTap: () {
                        ref.read(sessionProvider.notifier).setTemplate(template.id);
                        context.push('/picker');
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(libraryProvider).history;
    return Scaffold(
      appBar: AppBar(title: const Text('创作历史')),
      body: history.isEmpty
          ? const Center(child: Text('还没有创作记录'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: history.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = history[index];
                return SoftCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 4), Text(item.detail, style: const TextStyle(color: AppTheme.muted)), const SizedBox(height: 4), Text(item.createdAt, style: const TextStyle(fontSize: 12, color: AppTheme.muted))]),
                );
              },
            ),
    );
  }
}

class MembershipPage extends ConsumerWidget {
  const MembershipPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final account = ref.watch(accountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('会员中心')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SoftCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('当前额度', style: TextStyle(color: AppTheme.muted)),
                const SizedBox(height: 6),
                Text('${account.remaining} 次', style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                const Text('每生成一次三种配图方案，会用掉 1 次。失败会退回。这一版还没有支付，额度用完后可以换一个访客继续试用。', style: TextStyle(height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final TextEditingController _base = TextEditingController(text: ref.read(apiProvider).baseUrl);
  late final TextEditingController _email = TextEditingController(text: 'demo@yipai.app');
  late final TextEditingController _password = TextEditingController(text: 'demo1234');
  String? _message;

  @override
  void dispose() {
    _base.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('配图服务地址', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(controller: _base, decoration: const InputDecoration(filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide.none))),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () async {
              await ref.read(apiProvider).setBaseUrl(_base.text);
              setState(() => _message = '已保存服务地址');
            },
            child: const Text('保存地址'),
          ),
          const SizedBox(height: 20),
          const Text('演示账号', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(controller: _email, decoration: const InputDecoration(labelText: '邮箱', filled: true, fillColor: Colors.white)),
          const SizedBox(height: 8),
          TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: '密码', filled: true, fillColor: Colors.white)),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              try {
                await ref.read(accountProvider.notifier).login(_email.text, _password.text);
                setState(() => _message = '已登录');
              } catch (error) {
                setState(() => _message = error.toString());
              }
            },
            child: const Text('登录'),
          ),
          TextButton(
            onPressed: () async {
              await ref.read(accountProvider.notifier).logout();
              setState(() => _message = '已退出');
            },
            child: const Text('退出登录'),
          ),
          if (_message != null) Text(_message!, style: const TextStyle(color: AppTheme.muted)),
        ],
      ),
    );
  }
}
