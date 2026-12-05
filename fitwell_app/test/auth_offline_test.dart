import 'dart:convert';

import 'package:drift/native.dart';
import 'package:fitwell_app/data/local/database.dart';
import 'package:fitwell_app/data/remote/api_client.dart';
import 'package:fitwell_app/data/repositories/auth_repository.dart';
import 'package:fitwell_app/data/repositories/profile_repository.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Server with one account (demo@fitwell.lk / secret123) that can go offline.
class _AuthApi extends ApiClient {
  _AuthApi() : super(token: () => null, onUnauthorized: () {});
  bool online = true;

  @override
  Future<dynamic> post(String path, Object? body) async {
    if (!online) throw ApiException(ApiErrorKind.network, 'Cannot reach the FitWell server.');
    final b = body as Map<String, dynamic>;
    if (b['password'] != 'secret123') throw ApiException(ApiErrorKind.unauthorized, 'Incorrect email or password');
    return {
      'token': 'jwt-1',
      'user': {'id': 7, 'email': 'demo@fitwell.lk', 'fullName': 'Demo', 'dailyWaterGoalMl': 2500},
    };
  }
}

void main() {
  late _AuthApi api;
  late AuthRepository auth;
  late AppDatabase db;
  const storage = FlutterSecureStorage();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = AppDatabase(NativeDatabase.memory());
    api = _AuthApi();
    auth = AuthRepository(api, storage, prefs, db, ProfileRepository(prefs, db, () {}));
  });
  tearDown(() => db.close());

  test('pbkdf2 matches the published PBKDF2-HMAC-SHA256 test vectors', () {
    final salt = base64.encode(utf8.encode('salt'));
    String hex(String b64) => base64.decode(b64).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    expect(hex(pbkdf2('password', salt, 1)), '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    expect(hex(pbkdf2('password', salt, 4096)), 'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a');
  });

  test('after an online sign-in, the same user can sign in again offline and keeps their data', () async {
    await auth.login('demo@fitwell.lk', 'secret123');
    await db.enqueue('plans', 'p1', 'create', {'id': 'p1'});
    await auth.logout();
    expect(await AuthRepository.readStored(storage), isNull);

    api.online = false;
    final session = await auth.login(' Demo@FitWell.lk ', 'secret123');
    expect(session.userId, 7);
    expect(session.token, 'jwt-1');
    expect((await AuthRepository.readStored(storage))?.userId, 7);
    expect(await db.sendableOps(), hasLength(1), reason: 'unsent change kept for the next sync');

    final saved = await storage.read(key: 'auth.offline');
    expect(saved, isNot(contains('secret123')), reason: 'only a hash is stored');
  });

  test('offline: wrong password and other accounts are refused', () async {
    await auth.login('demo@fitwell.lk', 'secret123');
    await auth.logout();
    api.online = false;

    expect(() => auth.login('demo@fitwell.lk', 'wrong123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Incorrect email or password')));
    expect(() => auth.login('other@fitwell.lk', 'secret123'),
        throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('only the last account'))));
    expect(await AuthRepository.readStored(storage), isNull);
  });

  test('offline sign-in is refused when nobody has signed in online on this phone', () async {
    api.online = false;
    expect(() => auth.login('demo@fitwell.lk', 'secret123'), throwsA(isA<ApiException>()));
  });

  test('a wrong password online is not checked against the offline hash', () async {
    await auth.login('demo@fitwell.lk', 'secret123');
    expect(() => auth.login('demo@fitwell.lk', 'wrong123'),
        throwsA(isA<ApiException>().having((e) => e.kind, 'kind', ApiErrorKind.unauthorized)));
  });
}
