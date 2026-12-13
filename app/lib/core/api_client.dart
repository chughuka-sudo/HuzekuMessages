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
    Map<String, dynamic> body,
  ) async {
    final response = await http.post(
      _uri(path),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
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

