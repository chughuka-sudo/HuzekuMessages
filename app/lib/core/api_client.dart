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

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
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

