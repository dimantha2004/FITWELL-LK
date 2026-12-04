import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local/database.dart';
import '../remote/api_client.dart';
import 'profile_repository.dart';

class AuthSession {
  const AuthSession({required this.token, required this.userId, required this.email});
  final String token;
  final int userId;
  final String email;

  Map<String, dynamic> toJson() => {'token': token, 'userId': userId, 'email': email};
  factory AuthSession.fromJson(Map<String, dynamic> j) =>
      AuthSession(token: j['token'], userId: (j['userId'] as num).toInt(), email: j['email']);
}

/// Login, registration and session. The JWT is kept in secure storage.
class AuthRepository {
  AuthRepository(this.api, this.storage, this.prefs, this.db, this.profile);

  final ApiClient api;
  final FlutterSecureStorage storage;
  final SharedPreferences prefs;
  final AppDatabase db;
  final ProfileRepository profile;

  static const _kSession = 'auth.session';
  static const _kLastUser = 'auth.lastUserId';

  /// Reads the saved session before the app starts (used by main()).
  static Future<AuthSession?> readStored(FlutterSecureStorage storage) async {
    try {
      final raw = await storage.read(key: _kSession);
      return raw == null ? null : AuthSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null; // corrupted or unreadable storage: treat as signed out
    }
  }

  Future<AuthSession> login(String email, String password) async =>
      _start(await api.post('auth/login', {'email': email.trim(), 'password': password}));

  Future<AuthSession> register(String fullName, String email, String password) async => _start(
      await api.post('auth/register', {'fullName': fullName.trim(), 'email': email.trim(), 'password': password}));

  /// Full sign-out: token and all local data are removed from the device.
  Future<void> logout() async {
    await storage.delete(key: _kSession);
    await db.clearAll();
    await profile.clear();
    await prefs.remove(_kLastUser);
  }

  /// Token rejected: drop it but keep local data, so it syncs after signing in again.
  Future<void> expire() => storage.delete(key: _kSession);

  Future<AuthSession> _start(dynamic response) async {
    final body = response as Map<String, dynamic>;
    final user = body['user'] as Map<String, dynamic>;
    final session = AuthSession(token: body['token'], userId: (user['id'] as num).toInt(), email: user['email']);

    // A different account on this phone must never see or upload the previous user's data.
    if (prefs.getInt(_kLastUser) != session.userId) {
      await db.clearAll();
      await profile.clear();
    }
    await prefs.setInt(_kLastUser, session.userId);
    await storage.write(key: _kSession, value: jsonEncode(session.toJson()));
    await profile.applyServerRecord(user);
    return session;
  }
}
