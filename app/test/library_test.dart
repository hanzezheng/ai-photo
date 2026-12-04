import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yipai/data/api_client.dart';
import 'package:yipai/features/profile/profile_pages.dart';
import 'package:yipai/state/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('服务端作品覆盖标题并保留本地预览', () {
    final local = [
      Artwork(id: 'p1', title: '旧标题', style: 'cute', createdAt: '2020', previewBase64: 'preview', documentJson: '{}', photoBase64: 'photo'),
      Artwork(id: 'local-only', title: '只在本地', style: 'minimal', createdAt: '2019', previewBase64: '', documentJson: '{}'),
    ];
    final merged = mergeArtworks(local, [
      {
        'id': 'p1',
        'title': '旅途',
        'style': 'minimal',
        'document': {'style': 'minimal', 'layers': []},
        'sourceImageId': 'img-1',
        'taskId': 'task-1',
        'updatedAt': '2026-12-04T02:00:00Z',
      },
      {'id': 'p2', 'title': '新的', 'style': 'cute', 'document': {'layers': []}, 'updatedAt': '2026-12-04T03:00:00Z'},
    ]);

    final first = merged.firstWhere((item) => item.id == 'p1');
    expect(first.title, '旅途');
    expect(first.previewBase64, 'preview');
    expect(first.photoBase64, 'photo');
    expect(first.sourceImageId, 'img-1');
    expect(first.documentJson, contains('minimal'));
    expect(merged.map((item) => item.id), ['p1', 'p2', 'local-only']);
  });

  test('创作记录用来自服务端的同一条替换本地记录', () {
    final merged = mergeHistory(
      [HistoryItem(id: 'task-1', title: '本地', detail: '旧', createdAt: '2020')],
      [
        {'id': 'task-1', 'status': 'failed', 'analysis': {'category': 'food'}, 'error': '模型暂时不可用', 'createdAt': '2026-12-04T02:00:00Z'},
        {'id': 'task-2', 'status': 'succeeded', 'analysis': {'category': 'travel'}, 'createdAt': '2026-12-04T01:00:00Z'},
      ],
    );
    expect(merged, hasLength(2));
    expect(merged.first.id, 'task-1');
    expect(merged.first.title, '配图没有完成');
    expect(merged.first.detail, '美食分享 · 模型暂时不可用');
    expect(merged.last.title, '完成一次配图');
  });

  test('同步后标题来自服务端，预览留在账号缓存里', () async {
    SharedPreferences.setMockInitialValues({
      'token': 'token-a',
      'user_id': 'user-a',
      'library_user-a': jsonEncode({
        'artworks': [
          Artwork(id: 'p1', title: '旧标题', style: 'cute', createdAt: '2020', previewBase64: 'preview', documentJson: '{}', photoBase64: 'secret-photo').toJson(),
        ],
        'history': [],
        'favorites': ['tpl_travel_note'],
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _LibraryApi(prefs);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    await container.read(libraryProvider.notifier).bindAccount('user-a');

    final saved = container.read(libraryProvider).artworks.firstWhere((item) => item.id == 'p1');
    expect(saved.title, '旅途');
    expect(saved.previewBase64, 'preview');
    expect(saved.sourceImageId, 'img-1');
    expect(container.read(libraryProvider).artworks.map((item) => item.id), contains('p2'));
    expect(container.read(libraryProvider).favorites, {'tpl_food_menu'});
    expect(container.read(libraryProvider).history.single.title, '完成一次配图');
    final stored = prefs.getString('library_user-a')!;
    expect(stored, isNot(contains('secret-photo')));
    expect(stored, contains('preview'));
  });

  test('作品列表请求失败时保留当前列表', () async {
    SharedPreferences.setMockInitialValues({'token': 'token-a', 'user_id': 'user-a'});
    final prefs = await SharedPreferences.getInstance();
    final api = _LibraryApi(prefs)..failStatus = 401;
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    await container.read(libraryProvider.notifier).addArtwork(
          Artwork(id: 'keep', title: '还在', style: 'minimal', createdAt: '2020', previewBase64: 'preview', documentJson: '{}'),
        );
    await container.read(libraryProvider.notifier).sync();

    expect(container.read(libraryProvider).artworks.single.id, 'keep');
  });

  test('切换账号后只显示那个账号的作品', () async {
    SharedPreferences.setMockInitialValues({
      'token': 'token-a',
      'user_id': 'user-a',
      'library_user-a': jsonEncode({
        'artworks': [
          Artwork(id: 'guest-work', title: '访客的', style: 'minimal', createdAt: '2020', previewBase64: '', documentJson: '{}').toJson(),
        ],
        'history': [],
        'favorites': [],
      }),
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _LibraryApi(prefs);
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(libraryProvider).artworks.single.id, 'guest-work');
    api.projectRows = [
      {'id': 'demo-work', 'title': '演示', 'style': 'magazine', 'document': {'layers': []}, 'updatedAt': '2026-12-04T04:00:00Z'},
    ];
    await container.read(libraryProvider.notifier).bindAccount('user-b');

    expect(container.read(libraryProvider).artworks.map((item) => item.id), ['demo-work']);
    expect(prefs.getString('library_user-a'), contains('guest-work'));
  });

  test('尚未绑定账号的本地作品会进第一次同步，不会跟到另一个账号', () async {
    SharedPreferences.setMockInitialValues({
      'token': 'token-a',
      'artworks': jsonEncode([
        Artwork(id: 'legacy', title: '旧缓存', style: 'minimal', createdAt: '2020', previewBase64: 'preview', documentJson: '{}').toJson(),
      ]),
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _LibraryApi(prefs)..projectRows = [];
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(libraryProvider).artworks.single.id, 'legacy');
    await container.read(libraryProvider.notifier).bindAccount('user-a');
    expect(container.read(libraryProvider).artworks.single.id, 'legacy');

    api.projectRows = [
      {'id': 'demo-work', 'title': '演示', 'style': 'magazine', 'document': {'layers': []}, 'updatedAt': '2026-12-04T04:00:00Z'},
    ];
    await container.read(libraryProvider.notifier).bindAccount('user-b');
    expect(container.read(libraryProvider).artworks.map((item) => item.id), ['demo-work']);
  });

  test('创作时间显示到分钟', () {
    expect(formatWhen('not-a-date'), 'not-a-date');
    final shown = formatWhen('2026-12-04T02:54:00Z');
    expect(shown, matches(RegExp(r'2026-12-04 \d{2}:54')));
  });
}

class _LibraryApi extends ApiClient {
  _LibraryApi(super.prefs);

  List<dynamic> projectRows = [
    {
      'id': 'p1',
      'title': '旅途',
      'style': 'minimal',
      'document': {'style': 'minimal', 'layers': []},
      'sourceImageId': 'img-1',
      'updatedAt': '2026-12-04T02:00:00Z',
    },
    {'id': 'p2', 'title': '新的', 'style': 'cute', 'document': {'layers': []}, 'updatedAt': '2026-12-04T03:00:00Z'},
  ];
  List<dynamic> taskRows = [
    {'id': 'task-1', 'status': 'succeeded', 'analysis': {'category': 'travel'}, 'createdAt': '2026-12-04T02:00:00Z'},
  ];
  List<dynamic> templateRows = [
    {'id': 'tpl_food_menu', 'category': 'food', 'name': '今日菜单', 'blurb': '', 'style': 'cute', 'background': ['#FFFFFF'], 'stickers': [], 'favorite': true},
  ];
  int failStatus = 0;

  @override
  Future<List<dynamic>> projects() async {
    if (failStatus >= 400) throw ApiException('失败', failStatus);
    return projectRows;
  }

  @override
  Future<List<dynamic>> tasks() async => taskRows;

  @override
  Future<List<dynamic>> templates() async => templateRows;
}
