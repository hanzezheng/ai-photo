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
    } on ApiException catch (error) {
      if (error.status == 401) await clearExpiredToken(token);
    } catch (_) {}
  }

  Future<void> clearExpiredToken(String token) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs.getString('token') != token) return;
    await prefs.remove('token');
    await prefs.remove('display_name');
    if (state.token == token) state = const AccountState();
  }

  Future<void> logout() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('token');
    await prefs.remove('display_name');
    state = const AccountState();
  }

  Future<void> _apply(Map<String, dynamic> body) async {
    final token = body['accessToken'].toString();
    final name = body['displayName']?.toString() ?? '访客';
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString('token', token);
    await prefs.setString('display_name', name);
    state = AccountState(
      token: token,
      name: name,
      guest: body['guest'] == true,
      remaining: (body['quotaRemaining'] as num?)?.toInt() ?? 20,
      total: (body['quotaTotal'] as num?)?.toInt() ?? 20,
    );
  }
}

final accountProvider = NotifierProvider<AccountController, AccountState>(AccountController.new);

class Artwork {
  Artwork({required this.id, required this.title, required this.style, required this.createdAt, required this.previewBase64, required this.documentJson, this.photoBase64});

  final String id;
  final String title;
  final String style;
  final String createdAt;
  final String previewBase64;
  final String documentJson;
  final String? photoBase64;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'style': style,
        'createdAt': createdAt,
        'previewBase64': previewBase64,
        'documentJson': documentJson,
        'photoBase64': photoBase64,
      };

  factory Artwork.fromJson(Map<String, dynamic> json) => Artwork(
        id: json['id'].toString(),
        title: json['title']?.toString() ?? '未命名作品',
        style: json['style']?.toString() ?? 'minimal',
        createdAt: json['createdAt']?.toString() ?? '',
        previewBase64: json['previewBase64']?.toString() ?? '',
        documentJson: json['documentJson']?.toString() ?? '{}',
        photoBase64: json['photoBase64']?.toString(),
      );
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

class LibraryController extends Notifier<LibraryState> {
  static const _uuid = Uuid();

  @override
  LibraryState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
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

  Future<void> remember(String title, String detail) async {
    final next = [
      HistoryItem(id: _uuid.v4(), title: title, detail: detail, createdAt: DateTime.now().toIso8601String()),
      ...state.history,
    ].take(30).toList();
    state = LibraryState(artworks: state.artworks, favorites: state.favorites, history: next, templates: state.templates);
    await _save();
  }

  Future<void> addArtwork(Artwork artwork) async {
    final next = [artwork, ...state.artworks.where((item) => item.id != artwork.id)].take(6).toList();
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
    await ref.read(sharedPreferencesProvider).setStringList('favorites', next.toList());
    try {
      await ref.read(apiProvider).setFavorite(id, willAdd);
    } catch (_) {}
  }

  void setTemplates(List<DesignTemplate> templates, Set<String> favorites) {
    state = LibraryState(artworks: state.artworks, favorites: favorites, history: state.history, templates: templates);
    ref.read(sharedPreferencesProvider).setStringList('favorites', favorites.toList());
  }

  Future<void> _save() async {
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.setString('history', jsonEncode(state.history.map((item) => item.toJson()).toList()));
    try {
      await prefs.setString('artworks', jsonEncode(state.artworks.map((item) => item.toJson()).toList()));
    } catch (_) {
      final slim = state.artworks.map((item) => Artwork(id: item.id, title: item.title, style: item.style, createdAt: item.createdAt, previewBase64: '', documentJson: item.documentJson)).toList();
      await prefs.setString('artworks', jsonEncode(slim.map((item) => item.toJson()).toList()));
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
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);
