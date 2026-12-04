import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  ApiException(this.message, this.status);
  final String message;
  final int status;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.prefs);

  final SharedPreferences prefs;

  String get baseUrl => prefs.getString('api_base') ?? const String.fromEnvironment('API_BASE', defaultValue: 'http://127.0.0.1:8000');

  String? get token => prefs.getString('token');

  Future<void> setBaseUrl(String value) => prefs.setString('api_base', value.trim());

  Map<String, String> get _auth => {if (token != null) 'Authorization': 'Bearer $token'};

  Future<Map<String, dynamic>> guest() => _send(() => http.post(Uri.parse('$baseUrl/api/v1/auth/guest')));

  Future<Map<String, dynamic>> login(String email, String password) {
    return _send(
      () => http.post(
        Uri.parse('$baseUrl/api/v1/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      ),
    );
  }

  Future<Map<String, dynamic>> me() => _send(() => http.get(Uri.parse('$baseUrl/api/v1/me'), headers: _auth));

  Future<String> upload(Uint8List bytes) async {
    final request = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/images'));
    request.headers.addAll(_auth);
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: 'photo.png'));
    final streamed = await request.send().timeout(const Duration(seconds: 20));
    final response = await http.Response.fromStream(streamed);
    final body = _decode(response);
    return body['id'].toString();
  }

  Future<Map<String, dynamic>> createTask(String imageId, {String? category, String? templateId}) {
    return _send(
      () => http.post(
        Uri.parse('$baseUrl/api/v1/compose-tasks'),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'imageId': imageId, if (category != null) 'category': category, if (templateId != null) 'templateId': templateId}),
      ),
    );
  }

  Future<Map<String, dynamic>> getTask(String id) {
    return _send(() => http.get(Uri.parse('$baseUrl/api/v1/compose-tasks/$id'), headers: _auth));
  }

  Future<List<dynamic>> templates() async {
    final body = await _sendRaw(() => http.get(Uri.parse('$baseUrl/api/v1/templates'), headers: _auth));
    return jsonDecode(body) as List<dynamic>;
  }

  Future<List<dynamic>> projects() async {
    final body = await _sendRaw(() => http.get(Uri.parse('$baseUrl/api/v1/projects'), headers: _auth));
    return jsonDecode(body) as List<dynamic>;
  }

  Future<List<dynamic>> tasks() async {
    final body = await _sendRaw(() => http.get(Uri.parse('$baseUrl/api/v1/compose-tasks'), headers: _auth));
    return jsonDecode(body) as List<dynamic>;
  }

  Future<Uint8List> imageContent(String id) async {
    final response = await http.get(Uri.parse('$baseUrl/api/v1/images/$id/content'), headers: _auth).timeout(const Duration(seconds: 20));
    if (response.statusCode >= 400) {
      final dynamic body = response.bodyBytes.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
      final message = body is Map && body['message'] is String ? body['message'] as String : '图片读取失败';
      throw ApiException(message, response.statusCode);
    }
    return response.bodyBytes;
  }

  Future<void> setFavorite(String id, bool favorite) async {
    final uri = Uri.parse('$baseUrl/api/v1/templates/$id/favorite');
    await _send(() => favorite ? http.post(uri, headers: _auth) : http.delete(uri, headers: _auth));
  }

  Future<void> saveProject({
    required String id,
    required String title,
    required Map<String, dynamic> document,
    String? style,
    String? imageId,
    String? taskId,
  }) {
    return _send(
      () => http.put(
        Uri.parse('$baseUrl/api/v1/projects/$id'),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'title': title,
          'document': document,
          'style': style,
          'sourceImageId': imageId,
          'taskId': taskId,
        }),
      ),
    );
  }

  Future<void> recordExport(String projectId, int width, int height) {
    return _send(
      () => http.post(
        Uri.parse('$baseUrl/api/v1/projects/$projectId/exports'),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'width': width, 'height': height}),
      ),
    );
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    final response = await call().timeout(const Duration(seconds: 20));
    return _decode(response);
  }

  Future<String> _sendRaw(Future<http.Response> Function() call) async {
    final response = await call().timeout(const Duration(seconds: 20));
    _decode(response);
    return response.body;
  }

  Map<String, dynamic> _decode(http.Response response) {
    final dynamic body = response.body.isEmpty ? <String, dynamic>{} : jsonDecode(response.body);
    if (response.statusCode >= 400) {
      final message = body is Map && body['message'] is String ? body['message'] as String : '请求失败';
      throw ApiException(message, response.statusCode);
    }
    if (body is Map<String, dynamic>) return body;
    if (body is Map) return Map<String, dynamic>.from(body);
    return {'items': body};
  }
}
