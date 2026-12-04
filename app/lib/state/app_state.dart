import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../data/api_client.dart';
import '../domain/catalog.dart';
import '../domain/editor_document.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) => throw StateError('SharedPreferences 未就绪'));

final apiProvider = Provider<ApiClient>((ref) => ApiClient(ref.watch(sharedPreferencesProvider)));

class AccountState {
  const AccountState({this.token, this.name = '访客', this.guest = true, this.remaining = 20, this.total = 20, this.email});

  final String? token;
  final String name;
  final bool guest;
  final int remaining;
  final int total;
  final String? email;

  AccountState copyWith({String? token, String? name, bool? guest, int? remaining, int? total, String? email}) {
    return AccountState(
      token: token ?? this.token,
      name: name ?? this.name,
      guest: guest ?? this.guest,
      remaining: remaining ?? this.remaining,
      total: total ?? this.total,
      email: email ?? this.email,
    );
  }
}

class AccountController extends Notifier<AccountState> {
  var _restored = false;

  @override
  AccountState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final token = prefs.getString('token');
    if (token != null && !_restored) {
      _restored = true;
      Future.microtask(refresh);
    }
    return AccountState(token: token, name: prefs.getString('display_name') ?? '访客');
  }

  Future<void> ensureGuest() async {
    if (state.token != null) return;
    final body = await ref.read(apiProvider).guest();
    await _apply(body);
  }

  Future<void> login(String email, String password) async {
    final body = await ref.read(apiProvider).login(email, password);
    await _apply(body);
    await refresh();
  }

  Future<void> refresh() async {
    final token = state.token;
    if (token == null) return;
    try {
      final body = await ref.read(apiProvider).me();
      if (state.token != token) return;
      state = state.copyWith(
        name: body['displayName']?.toString() ?? state.name,
        guest: body['guest'] == true,
        remaining: (body['quotaRemaining'] as num?)?.toInt() ?? state.remaining,
        total: (body['quotaTotal'] as num?)?.toInt() ?? state.total,
        email: body['email']?.toString(),
      );
      await ref.read(sharedPreferencesProvider).setString('display_name', state.name);
      final userId = body['userId']?.toString();
      if (userId != null && userId.isNotEmpty) {
        await ref.read(sharedPreferencesProvider).setString('user_id', userId);
        await ref.read(libraryProvider.notifier).bindAccount(userId);
      }
    } on ApiException catch (error) {
      if (error.status == 401) await clearExpiredToken(token);
    } catch (_) {}
  }

  Future<void> clearExpiredToken(String token) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString('token') != token) return;
    await prefs.remove('token');
    await prefs.remove('display_name');
    await prefs.remove('user_id');
    if (state.token == token) state = const AccountState();
    ref.read(libraryProvider.notifier).showSignedOut();
  }

  Future<void> logout() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('token');
    await prefs.remove('display_name');
    await prefs.remove('user_id');
    state = const AccountState();
    ref.read(libraryProvider.notifier).showSignedOut();
  }

  Future<void> _apply(Map<String, dynamic> body) async {
    final token = body['accessToken'].toString();
    final name = body['displayName']?.toString() ?? '访客';
    final userId = body['userId']?.toString();
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString('token', token);
    await prefs.setString('display_name', name);
    if (userId != null && userId.isNotEmpty) await prefs.setString('user_id', userId);
    state = AccountState(
      token: token,
      name: name,
      guest: body['guest'] == true,
      remaining: (body['quotaRemaining'] as num?)?.toInt() ?? 20,
      total: (body['quotaTotal'] as num?)?.toInt() ?? 20,
      email: body['email']?.toString(),
    );
    if (userId != null && userId.isNotEmpty) {
      await ref.read(libraryProvider.notifier).bindAccount(userId);
    }
  }
}

final accountProvider = NotifierProvider<AccountController, AccountState>(AccountController.new);

class Artwork {
  Artwork({
    required this.id,
    required this.title,
    required this.style,
    required this.createdAt,
    required this.previewBase64,
    required this.documentJson,
    this.photoBase64,
    this.sourceImageId,
    this.taskId,
  });

  final String id;
  final String title;
  final String style;
  final String createdAt;
  final String previewBase64;
  final String documentJson;
  final String? photoBase64;
  final String? sourceImageId;
  final String? taskId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'style': style,
        'createdAt': createdAt,
        'previewBase64': previewBase64,
        'documentJson': documentJson,
        'photoBase64': photoBase64,
        'sourceImageId': sourceImageId,
        'taskId': taskId,
      };

  factory Artwork.fromJson(Map<String, dynamic> json) => Artwork(
        id: json['id'].toString(),
        title: json['title']?.toString() ?? '未命名作品',
        style: json['style']?.toString() ?? 'minimal',
        createdAt: json['createdAt']?.toString() ?? '',
        previewBase64: json['previewBase64']?.toString() ?? '',
        documentJson: json['documentJson']?.toString() ?? '{}',
        photoBase64: json['photoBase64']?.toString(),
        sourceImageId: json['sourceImageId']?.toString(),
        taskId: json['taskId']?.toString(),
      );
}

List<Artwork> mergeArtworks(List<Artwork> local, List<dynamic> remote) {
  final byId = {for (final item in local) item.id: item};
  final seen = <String>{};
  final merged = <Artwork>[];
  for (final item in remote) {
    final raw = Map<String, dynamic>.from(item as Map);
    final id = raw['id'].toString();
    seen.add(id);
    final existing = byId[id];
    final document = raw['document'];
    merged.add(
      Artwork(
        id: id,
        title: raw['title']?.toString() ?? existing?.title ?? '未命名作品',
        style: raw['style']?.toString() ?? existing?.style ?? 'minimal',
        createdAt: raw['updatedAt']?.toString() ?? existing?.createdAt ?? '',
        previewBase64: existing?.previewBase64 ?? '',
        documentJson: document is Map ? jsonEncode(document) : existing?.documentJson ?? '{}',
        photoBase64: existing?.photoBase64,
        sourceImageId: raw['sourceImageId']?.toString() ?? existing?.sourceImageId,
        taskId: raw['taskId']?.toString() ?? existing?.taskId,
      ),
    );
  }
  for (final item in local) {
    if (!seen.contains(item.id)) merged.add(item);
  }
  return merged;
}

HistoryItem historyFromTask(Map<String, dynamic> raw) {
  final status = raw['status']?.toString() ?? '';
  final analysis = raw['analysis'];
  final category = analysis is Map ? analysis['category']?.toString() : null;
  final label = categoryLabels[category] ?? '配图';
  final title = switch (status) {
    'succeeded' => '完成一次配图',
    'failed' => '配图没有完成',
    'running' || 'pending' => '正在配图',
    _ => '配图',
  };
  final error = raw['error']?.toString();
  final detail = error != null && error.isNotEmpty ? '$label · $error' : label;
  return HistoryItem(id: raw['id'].toString(), title: title, detail: detail, createdAt: raw['createdAt']?.toString() ?? '');
}

List<HistoryItem> mergeHistory(List<HistoryItem> local, List<dynamic> remote) {
  final fromServer = remote.map((item) => historyFromTask(Map<String, dynamic>.from(item as Map))).toList();
  final remoteIds = fromServer.map((item) => item.id).toSet();
  return [...local.where((item) => !remoteIds.contains(item.id)), ...fromServer].take(30).toList();
}

class HistoryItem {
  HistoryItem({required this.id, required this.title, required this.detail, required this.createdAt});

  final String id;
  final String title;
  final String detail;
  final String createdAt;

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'detail': detail, 'createdAt': createdAt};

  factory HistoryItem.fromJson(Map<String, dynamic> json) => HistoryItem(
        id: json['id'].toString(),
        title: json['title']?.toString() ?? '',
        detail: json['detail']?.toString() ?? '',
        createdAt: json['createdAt']?.toString() ?? '',
      );
}

class LibraryState {
  const LibraryState({this.artworks = const [], this.favorites = const {}, this.history = const [], this.templates = localTemplates});

  final List<Artwork> artworks;
  final Set<String> favorites;
  final List<HistoryItem> history;
  final List<DesignTemplate> templates;
}

LibraryState readLibraryCache(SharedPreferences prefs, String? userId) {
  if (userId != null) {
    final raw = prefs.getString('library_$userId');
    if (raw == null) return const LibraryState();
    final blob = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final artworks = (blob['artworks'] as List? ?? const []).map((item) => Artwork.fromJson(Map<String, dynamic>.from(item as Map))).toList();
    final history = (blob['history'] as List? ?? const []).map((item) => HistoryItem.fromJson(Map<String, dynamic>.from(item as Map))).toList();
    final favorites = (blob['favorites'] as List? ?? const []).map((item) => item.toString()).toSet();
    return LibraryState(artworks: artworks, favorites: favorites, history: history);
  }
  List<Artwork> artworks = const [];
  List<HistoryItem> history = const [];
  final rawArt = prefs.getString('artworks');
  final rawHistory = prefs.getString('history');
  if (rawArt != null) {
    artworks = (jsonDecode(rawArt) as List).map((item) => Artwork.fromJson(Map<String, dynamic>.from(item as Map))).toList();
  }
  if (rawHistory != null) {
    history = (jsonDecode(rawHistory) as List).map((item) => HistoryItem.fromJson(Map<String, dynamic>.from(item as Map))).toList();
  }
  return LibraryState(artworks: artworks, favorites: prefs.getStringList('favorites')?.toSet() ?? {}, history: history);
}

class LibraryController extends Notifier<LibraryState> {
  static const _uuid = Uuid();
  String? _userId;

  @override
  LibraryState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    _userId = prefs.getString('user_id');
    return readLibraryCache(prefs, _userId);
  }

  Future<void> bindAccount(String userId) async {
    final switching = _userId != null && _userId != userId;
    _userId = userId;
    if (switching) {
      state = readLibraryCache(ref.read(sharedPreferencesProvider), userId);
    }
    await sync();
  }

  void showSignedOut() {
    _userId = null;
    state = const LibraryState();
  }

  Future<void> sync() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = _userId ?? prefs.getString('user_id');
    if (userId == null || ref.read(apiProvider).token == null) return;
    _userId = userId;
    try {
      final api = ref.read(apiProvider);
      final projectRows = await api.projects();
      final taskRows = await api.tasks();
      final templateRows = await api.templates();
      if (_userId != userId) return;
      final templates = templateRows.map((item) => DesignTemplate.fromJson(Map<String, dynamic>.from(item as Map))).toList();
      final favorites = templateRows.where((item) => item is Map && item['favorite'] == true).map((item) => (item as Map)['id'].toString()).toSet();
      state = LibraryState(
        artworks: mergeArtworks(state.artworks, projectRows),
        favorites: favorites,
        history: mergeHistory(state.history, taskRows),
        templates: templates.isEmpty ? state.templates : templates,
      );
      await _save();
    } on ApiException {
      return;
    } catch (_) {}
  }

  Future<void> remember(String title, String detail, {String? id}) async {
    final itemId = id ?? _uuid.v4();
    final next = [
      HistoryItem(id: itemId, title: title, detail: detail, createdAt: DateTime.now().toIso8601String()),
      ...state.history.where((item) => item.id != itemId),
    ].take(30).toList();
    state = LibraryState(artworks: state.artworks, favorites: state.favorites, history: next, templates: state.templates);
    await _save();
  }

  Future<void> addArtwork(Artwork artwork) async {
    final next = [artwork, ...state.artworks.where((item) => item.id != artwork.id)];
    state = LibraryState(artworks: next, favorites: state.favorites, history: state.history, templates: state.templates);
    await _save();
  }

  Future<void> toggleFavorite(String id, {bool? remote}) async {
    final next = {...state.favorites};
    final willAdd = remote ?? !next.contains(id);
    if (willAdd) {
      next.add(id);
    } else {
      next.remove(id);
    }
    state = LibraryState(artworks: state.artworks, favorites: next, history: state.history, templates: state.templates);
    await _save();
    try {
      await ref.read(apiProvider).setFavorite(id, willAdd);
    } catch (_) {}
  }

  Future<void> setTemplates(List<DesignTemplate> templates, Set<String> favorites) async {
    state = LibraryState(artworks: state.artworks, favorites: favorites, history: state.history, templates: templates);
    await _save();
  }

  Future<void> _save() async {
    final prefs = ref.read(sharedPreferencesProvider);
    final userId = _userId ?? prefs.getString('user_id');
    final history = jsonEncode(state.history.map((item) => item.toJson()).toList());
    final favorites = state.favorites.toList();
    Future<void> write(List<Artwork> artworks) async {
      final payload = jsonEncode({
        'artworks': artworks.map((item) => item.toJson()..remove('photoBase64')).toList(),
        'history': jsonDecode(history),
        'favorites': favorites,
      });
      if (userId == null) {
        await prefs.setString('artworks', jsonEncode(artworks.map((item) => item.toJson()..remove('photoBase64')).toList()));
        await prefs.setString('history', history);
        await prefs.setStringList('favorites', favorites);
        return;
      }
      await prefs.setString('library_$userId', payload);
    }

    try {
      await write(state.artworks);
    } catch (_) {
      final slim = state.artworks
          .map((item) => Artwork(id: item.id, title: item.title, style: item.style, createdAt: item.createdAt, previewBase64: '', documentJson: item.documentJson, sourceImageId: item.sourceImageId, taskId: item.taskId))
          .toList();
      await write(slim);
    }
  }
}

final libraryProvider = NotifierProvider<LibraryController, LibraryState>(LibraryController.new);

class SessionState {
  const SessionState({
    this.photos = const [],
    this.index = 0,
    this.templateId,
    this.analysis,
    this.schemes = const [],
    this.schemeIndex = 0,
    this.notice,
    this.taskId,
    this.imageId,
    this.projectId,
    this.editing,
    this.editingPhoto,
  });

  final List<Uint8List> photos;
  final int index;
  final String? templateId;
  final Map<String, dynamic>? analysis;
  final List<EditorDocument> schemes;
  final int schemeIndex;
  final String? notice;
  final String? taskId;
  final String? imageId;
  final String? projectId;
  final EditorDocument? editing;
  final Uint8List? editingPhoto;

  Uint8List? get primary => photos.isEmpty ? null : photos[index.clamp(0, photos.length - 1)];
}

class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() => const SessionState();

  void setTemplate(String? id) => state = SessionState(photos: state.photos, index: state.index, templateId: id);

  void setPhotos(List<Uint8List> photos, {int index = 0}) {
    state = SessionState(photos: photos, index: index, templateId: state.templateId);
  }

  void setResult({
    required Map<String, dynamic>? analysis,
    required List<EditorDocument> schemes,
    String? notice,
    String? taskId,
    String? imageId,
  }) {
    state = SessionState(
      photos: state.photos,
      index: state.index,
      templateId: state.templateId,
      analysis: analysis,
      schemes: schemes,
      notice: notice,
      taskId: taskId,
      imageId: imageId,
    );
  }

  void selectScheme(int index) {
    state = SessionState(
      photos: state.photos,
      index: state.index,
      templateId: state.templateId,
      analysis: state.analysis,
      schemes: state.schemes,
      schemeIndex: index,
      notice: state.notice,
      taskId: state.taskId,
      imageId: state.imageId,
      projectId: state.projectId,
      editing: state.editing,
      editingPhoto: state.editingPhoto,
    );
  }

  void edit(EditorDocument document, {Uint8List? photo}) {
    state = SessionState(
      photos: state.photos,
      index: state.index,
      templateId: state.templateId,
      analysis: state.analysis,
      schemes: state.schemes,
      schemeIndex: state.schemeIndex,
      notice: state.notice,
      taskId: state.taskId,
      imageId: state.imageId,
      editing: document,
      editingPhoto: photo ?? state.primary,
    );
  }

  void openSaved(EditorDocument document, {Uint8List? photo, String? projectId, String? imageId, String? taskId}) {
    state = SessionState(
      photos: state.photos,
      index: state.index,
      templateId: state.templateId,
      analysis: state.analysis,
      schemes: state.schemes,
      schemeIndex: state.schemeIndex,
      notice: state.notice,
      taskId: taskId,
      imageId: imageId,
      projectId: projectId,
      editing: document,
      editingPhoto: photo,
    );
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
