import 'dart:convert';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({http.Client? httpClient, String? baseUrl})
    : _httpClient = httpClient ?? http.Client(),
      baseUrl = baseUrl ?? _defaultBaseUrl;

  static const _dartDefineBaseUrl = String.fromEnvironment('SAM_API_BASE_URL');
  static const _emulatorBaseUrl = 'http://10.0.2.2:3000';

  static String get _defaultBaseUrl {
    if (_dartDefineBaseUrl.isNotEmpty) {
      return _dartDefineBaseUrl;
    }

    final envBaseUrl =
        dotenv.isInitialized ? dotenv.env['SAM_API_BASE_URL'] : null;
    if (envBaseUrl != null && envBaseUrl.isNotEmpty) {
      return envBaseUrl;
    }

    return _emulatorBaseUrl;
  }

  final http.Client _httpClient;
  final String baseUrl;
  String? _token;

  String? get token => _token;

  void setToken(String? token) {
    _token = token;
  }

  Future<Map<String, dynamic>> get(String path) async {
    final response = await _httpClient.get(_uri(path), headers: _headers());
    return _decode(response);
  }

  Future<Map<String, dynamic>> post(
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) async {
    final response = await _httpClient.post(
      _uri(path),
      headers: _headers(authenticated: authenticated),
      body: jsonEncode(body ?? const {}),
    );
    return _decode(response);
  }

  Uri _uri(String path) {
    return Uri.parse('$baseUrl$path');
  }

  Map<String, String> _headers({bool authenticated = true}) {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (authenticated) {
      final token = _token;
      if (token == null || token.isEmpty) {
        throw const ApiException('Nicht angemeldet.');
      }
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Map<String, dynamic> _decode(http.Response response) {
    final decoded =
        response.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final error = decoded['error'] as Map<String, dynamic>?;
      throw ApiException(
        (error?['message'] as String?) ?? 'API Fehler',
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }
}
