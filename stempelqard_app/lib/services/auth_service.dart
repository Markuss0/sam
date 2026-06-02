import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_user.dart';
import 'api_client.dart';

class AuthSession {
  const AuthSession({required this.user, required this.token});

  final AppUser user;
  final String token;
}

class AuthService {
  AuthService({required ApiClient apiClient}) : _apiClient = apiClient;

  static const _tokenKey = 'sam.authToken';

  final ApiClient _apiClient;

  String? get token => _apiClient.token;

  Future<AuthSession?> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      return null;
    }

    _apiClient.setToken(token);
    try {
      final response = await _apiClient.get('/auth/me');
      final user = AppUser.fromJson(response['user'] as Map<String, dynamic>);
      return AuthSession(user: user, token: token);
    } on ApiException {
      await logout();
      return null;
    }
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final response = await _apiClient.post(
      '/auth/login',
      authenticated: false,
      body: {'email': email.trim(), 'password': password},
    );
    return _saveSession(response);
  }

  Future<AuthSession> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final response = await _apiClient.post(
      '/auth/register',
      authenticated: false,
      body: {
        'email': email.trim(),
        'password': password,
        'displayName': displayName.trim(),
      },
    );
    return _saveSession(response);
  }

  Future<void> logout() async {
    _apiClient.setToken(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<AuthSession> _saveSession(Map<String, dynamic> response) async {
    final token = response['token'] as String;
    final user = AppUser.fromJson(response['user'] as Map<String, dynamic>);
    _apiClient.setToken(token);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    return AuthSession(user: user, token: token);
  }
}
