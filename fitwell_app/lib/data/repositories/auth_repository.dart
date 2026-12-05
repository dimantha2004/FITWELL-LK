import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';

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
  static const _kOffline = 'auth.offline';

  /// Reads the saved session before the app starts (used by main()).
  static Future<AuthSession?> readStored(FlutterSecureStorage storage) async {
    try {
      final raw = await storage.read(key: _kSession);
      return raw == null ? null : AuthSession.fromJson(jsonDecode(raw));
    } catch (_) {
      return null; // corrupted or unreadable storage: treat as signed out
    }
  }

  /// Falls back to the offline check when the server cannot be reached.
  Future<AuthSession> login(String email, String password) async {
    final dynamic response;
    try {
      response = await api.post('auth/login', {'email': email.trim(), 'password': password});
    } on ApiException catch (e) {
      if (!e.isTransient) rethrow;
      return _offlineLogin(email, password, e);
    }
    return _start(response, password);
  }

  Future<AuthSession> register(String fullName, String email, String password) async => _start(
      await api.post('auth/register', {'fullName': fullName.trim(), 'email': email.trim(), 'password': password}),
      password);

  /// Removes only the token. Local data stays so the same user can sign in again offline;
  /// it is cleared when a different account signs in.
  Future<void> logout() => storage.delete(key: _kSession);

  /// Token rejected: drop it but keep local data, so it syncs after signing in again.
  Future<void> expire() => storage.delete(key: _kSession);

  Future<AuthSession> _start(dynamic response, String password) async {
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

    // Only a salted PBKDF2 hash is kept, never the password itself.
    final salt = base64.encode(List.generate(16, (_) => Random.secure().nextInt(256)));
    final hash = await Isolate.run(() => pbkdf2(password, salt));
    await storage.write(
        key: _kOffline,
        value: jsonEncode({'email': _norm(session.email), 'salt': salt, 'hash': hash, 'session': session.toJson()}));
    return session;
  }

  /// Signs the last account used on this phone back in without the server.
  Future<AuthSession> _offlineLogin(String email, String password, ApiException cause) async {
    Map<String, dynamic>? saved;
    try {
      final raw = await storage.read(key: _kOffline);
      if (raw != null) saved = jsonDecode(raw);
    } catch (_) {}
    if (saved == null || saved['email'] != _norm(email)) {
      throw ApiException(cause.kind, '${cause.message} Without a connection, only the last account used on this phone can sign in.');
    }
    final salt = saved['salt'] as String;
    if (await Isolate.run(() => pbkdf2(password, salt)) != saved['hash']) {
      throw ApiException(ApiErrorKind.unauthorized, 'Incorrect email or password');
    }
    // The saved token is reused; if it has expired, the next sync asks the user to sign in online.
    final session = AuthSession.fromJson(saved['session']);
    await storage.write(key: _kSession, value: jsonEncode(session.toJson()));
    return session;
  }

  static String _norm(String email) => email.trim().toLowerCase();
}

/// PBKDF2-HMAC-SHA256 (RFC 8018) with one 32-byte block; [salt] is base64.
// ponytail: 100k rounds in pure Dart (~0.1-1 s on a phone); a native KDF could afford more.
String pbkdf2(String password, String salt, [int rounds = 100000]) {
  final mac = Hmac(sha256, utf8.encode(password));
  var u = mac.convert([...base64.decode(salt), 0, 0, 0, 1]).bytes;
  final out = List.of(u);
  for (var i = 1; i < rounds; i++) {
    u = mac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return base64.encode(out);
}
