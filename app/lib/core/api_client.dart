import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int statusCode;

  const ApiException(this.message, this.statusCode);

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({required this.baseUrl});

  final String baseUrl;

  Uri _uri(String path) {
    final normalized = baseUrl.trim().replaceFirst(RegExp(r'/+$'), '');
    if (normalized.isEmpty) {
      throw const ApiException('Set the server URL before signing in.', 0);
    }
    final baseUri = Uri.tryParse(normalized);
    if (baseUri == null ||
        !baseUri.hasScheme ||
        (baseUri.scheme != 'https' && baseUri.scheme != 'http') ||
        baseUri.host.isEmpty) {
      throw const ApiException(
        'Server URL must be a valid HTTP or HTTPS address.',
        0,
      );
    }
    return baseUri.replace(path: '${baseUri.path}$path');
  }

  Future<Map<String, dynamic>> register({
    required String username,
    required String password,
  }) {
    return _post('/auth/register', {
      'username': username,
      'password': password,
    });
  }

  Future<Map<String, dynamic>> login({
    required String username,
    required String password,
  }) {
    return _post('/auth/login', {
      'username': username,
      'password': password,
    });
  }

  Future<Map<String, dynamic>> me(String token) async {
    final response = await http.get(
      _uri('/me'),
      headers: {'Authorization': 'Bearer $token'},
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> updateMe(
    String token, {
    String? username,
  }) {
    return _patch('/me', token, {
      if (username != null) 'username': username,
    });
  }

  Future<Map<String, dynamic>> createRoom(
    String token, {
    required String name,
    required int maxMembers,
    String? password,
  }) {
    return _post('/rooms', {
      'name': name,
      'max_members': maxMembers,
      if (password != null && password.isNotEmpty) 'password': password,
    }, token: token);
  }

  Future<Map<String, dynamic>> listRooms(String token) {
    return _get('/rooms', token);
  }

  Future<Map<String, dynamic>> joinRoom(
    String token, {
    required String roomCode,
    String? password,
  }) {
    return _post(
      '/rooms/${Uri.encodeComponent(roomCode)}/join',
      {'password': password},
      token: token,
    );
  }

  Future<Map<String, dynamic>> listMembers(String token, int roomId) {
    return _get('/rooms/$roomId/members', token);
  }

  Future<Map<String, dynamic>> leaveRoom(String token, int roomId) {
    return _delete('/rooms/$roomId/membership', token);
  }

  Future<Map<String, dynamic>> messageHistory(
    String token,
    int roomId,
  ) {
    return _get('/rooms/$roomId/messages', token);
  }

  Future<Map<String, dynamic>> sendMessage(
    String token,
    int roomId,
    String text,
  ) {
    return _post(
      '/rooms/$roomId/messages',
      {'text': text},
      token: token,
    );
  }

  Future<void> checkHealth() async {
    final response = await http.get(_uri('/health'));
    if (response.statusCode != 200) {
      throw ApiException(
        'Server health check failed (${response.statusCode}).',
        response.statusCode,
      );
    }
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (decoded['status'] != 'ok') {
      throw const ApiException('Server is not ready.', 503);
    }
  }

  Uri websocketUri(String path) {
    final uri = _uri(path);
    return uri.replace(
      scheme: uri.scheme == 'https' ? 'wss' : 'ws',
    );
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    final response = await http.post(
      _uri(path),
      headers: {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _patch(
    String path,
    String token,
    Map<String, dynamic> body,
  ) async {
    final response = await http.patch(
      _uri(path),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      },
      body: jsonEncode(body),
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _get(String path, String token) async {
    final response = await http.get(
      _uri(path),
      headers: {'Authorization': 'Bearer $token'},
    );
    return _decode(response);
  }

  Future<Map<String, dynamic>> _delete(
    String path,
    String token,
  ) async {
    final response = await http.delete(
      _uri(path),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode == 204) return <String, dynamic>{};
    return _decode(response);
  }

  Map<String, dynamic> _decode(http.Response response) {
    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        decoded['error']?.toString() ?? 'Request failed.',
        response.statusCode,
      );
    }
    return decoded;
  }
}

