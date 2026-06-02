import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:google_sign_in/google_sign_in.dart';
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
  static const _googleClientIdFromDefine = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
  );
  static const _googleServerClientIdFromDefine = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );

  final ApiClient _apiClient;
  Future<void>? _googleInitializeFuture;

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

  Future<AuthSession> loginWithGoogle() async {
    try {
      await _ensureGoogleInitialized();
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const ApiException(
          'Google Login wird auf dieser Plattform nicht unterstuetzt.',
        );
      }

      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const ApiException('Google Login hat keinen Token geliefert.');
      }

      final response = await _apiClient.post(
        '/auth/google',
        authenticated: false,
        body: {'idToken': idToken},
      );
      return _saveSession(response);
    } on GoogleSignInException catch (error) {
      throw ApiException(_googleErrorMessage(error));
    }
  }

  Future<void> logout() async {
    _apiClient.setToken(null);
    if (_googleInitializeFuture != null) {
      await GoogleSignIn.instance.signOut();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  Future<void> _ensureGoogleInitialized() async {
    final serverClientId = _configValue(
      fromDefine: _googleServerClientIdFromDefine,
      envKey: 'GOOGLE_SERVER_CLIENT_ID',
    );
    if (serverClientId == null) {
      throw const ApiException('Google Login ist noch nicht konfiguriert.');
    }

    _googleInitializeFuture ??= GoogleSignIn.instance.initialize(
      clientId: _configValue(
        fromDefine: _googleClientIdFromDefine,
        envKey: 'GOOGLE_CLIENT_ID',
      ),
      serverClientId: serverClientId,
    );

    try {
      await _googleInitializeFuture;
    } catch (_) {
      _googleInitializeFuture = null;
      rethrow;
    }
  }

  String? _configValue({required String fromDefine, required String envKey}) {
    if (fromDefine.isNotEmpty) {
      return fromDefine;
    }
    final value = dotenv.isInitialized ? dotenv.env[envKey] : null;
    if (value != null && value.isNotEmpty) {
      return value;
    }
    return null;
  }

  String _googleErrorMessage(GoogleSignInException error) {
    return switch (error.code) {
      GoogleSignInExceptionCode.canceled ||
      GoogleSignInExceptionCode
          .interrupted => 'Google Login wurde abgebrochen.',
      GoogleSignInExceptionCode.clientConfigurationError =>
        'Google Login ist nicht richtig konfiguriert.',
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google Login ist nicht richtig konfiguriert.',
      GoogleSignInExceptionCode.uiUnavailable =>
        'Google Login ist gerade nicht verfuegbar.',
      GoogleSignInExceptionCode.userMismatch =>
        'Google Login passt nicht zum aktuellen Benutzer.',
      GoogleSignInExceptionCode.unknownError => 'Google Login fehlgeschlagen.',
    };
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
