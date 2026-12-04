import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:fitwell_app/data/local/database.dart';
import 'package:fitwell_app/data/remote/api_client.dart';
import 'package:fitwell_app/data/repositories/feature_repositories.dart';
import 'package:fitwell_app/data/sync/sync_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// In-memory fake of the API (upsert by id, last-write-wins) that can go offline.
class FakeApi extends ApiClient {
  FakeApi() : super(token: () => 'token', onUnauthorized: () {});

  bool online = true;
  final Map<String, Map<String, Map<String, dynamic>>> store = {};
  final List<String> calls = [];
  ApiException? nextError;
  Future<void> Function()? duringPost;

  Map<String, Map<String, dynamic>> _col(String r) => store.putIfAbsent(r, () => {});

  void _check(String call) {
    calls.add(call);
    if (!online) throw ApiException(ApiErrorKind.network, 'offline');
    final e = nextError;
    if (e != null) {
      nextError = null;
      throw e;
    }
  }

  Map<String, dynamic> _stamp(Map<String, dynamic> body) =>
      {...body, 'createdAt': body['createdAt'] ?? body['updatedAt'], 'updatedAt': body['updatedAt']};

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    _check('GET $path');
    if (path == 'users/me') return {'fullName': 'Test', 'email': 't@t.lk', 'dailyWaterGoalMl': 2500};
    return _col(path).values.toList();
  }

  @override
  Future<dynamic> post(String path, Object? body) async {
    _check('POST $path');
    await duringPost?.call();
    final b = body as Map<String, dynamic>;
    return _col(path).putIfAbsent(b['id'], () => _stamp(b)); // duplicate POST returns existing
  }

  @override
  Future<dynamic> put(String path, Object? body) async {
    _check('PUT $path');
    final parts = path.split('/');
    final col = _col(parts[0]);
    final b = body as Map<String, dynamic>;
    final existing = col[parts[1]];
    if (existing != null && DateTime.parse(b['updatedAt']).isBefore(DateTime.parse(existing['updatedAt']))) {
      throw ApiException(ApiErrorKind.conflict, 'newer on server', statusCode: 409, current: existing);
    }
    return col[parts[1]] = _stamp(b);
  }

  @override
  Future<void> delete(String path) async {
    _check('DELETE $path');
    final parts = path.split('/');
    _col(parts[0]).remove(parts[1]);
  }
}

/// Answers every request with a fixed page, like a Wi-Fi login portal.
class _PortalAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async =>
      ResponseBody.fromString('<html>Please log in</html>', 200, headers: {
        Headers.contentTypeHeader: ['text/html'],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  late AppDatabase db;
  late FakeApi api;
  late PlanRepository plans;
  late SessionRepository sessions;
  late SyncEngine engine;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    api = FakeApi();
    plans = PlanRepository(db, () {});
    sessions = SessionRepository(db, () {});
    engine = SyncEngine(db, api, [plans, sessions]);
  });
  tearDown(() => db.close());

  Future<WorkoutPlan> savePlan(String name, {WorkoutPlan? existing}) async {
    await plans.upsert(
      existing: existing,
      name: name,
      category: 'STRENGTH',
      difficulty: 'BEGINNER',
      durationMinutes: 30,
      exercises: const [Exercise(name: 'Squat', sets: 3, reps: 10, restSeconds: 60)],
    );
    return (await plans.watch(query: name).first).single;
  }

  Future<List<PendingOp>> ops() => db.select(db.pendingOps).get();

  test('offline create is stored locally and queued, then uploaded when back online', () async {
    api.online = false;
    final plan = await savePlan('Offline legs');

    expect(plan.synced, isFalse);
    expect((await ops()).single.operation, 'create');

    await expectLater(engine.push(), throwsA(isA<ApiException>()));
    expect(await ops(), hasLength(1), reason: 'nothing is lost while offline');
    expect((await ops()).single.attempts, 0, reason: 'network errors do not count as failed attempts');

    api.online = true;
    final report = await engine.push();
    expect(report.pushed, 1);
    expect(await ops(), isEmpty);
    expect(api.store['plans']!.keys, [plan.id], reason: 'server uses the id generated on the phone');
    expect((await plans.watch().first).single.synced, isTrue);
  });

  test('several offline edits to one record are collapsed into one request', () async {
    api.online = false;
    var plan = await savePlan('Draft');
    plan = await savePlan('Draft v2', existing: plan);
    await savePlan('Draft v3', existing: plan);

    final queued = await ops();
    expect(queued, hasLength(1));
    expect(queued.single.operation, 'update');
    expect(jsonDecode(queued.single.payload!)['name'], 'Draft v3');

    api.online = true;
    await engine.push();
    expect(api.calls.where((c) => c.startsWith('PUT')), hasLength(1));
    expect(api.store['plans']!.values.single['name'], 'Draft v3');
  });

  test('delete is queued offline and removes the record on the server', () async {
    final plan = await savePlan('To delete');
    await engine.push();
    expect(api.store['plans'], hasLength(1));

    api.online = false;
    await plans.delete(plan.id);
    expect(await plans.watch().first, isEmpty);
    expect((await ops()).single.operation, 'delete');

    api.online = true;
    await engine.push();
    expect(api.store['plans'], isEmpty);
    expect(await ops(), isEmpty);
  });

  test('replaying the same create does not create a duplicate', () async {
    final plan = await savePlan('Once');
    final payload = (await ops()).single.payload!;
    await engine.push();
    // Simulate a retry of a request whose response was lost.
    await db.into(db.pendingOps).insert(PendingOpsCompanion.insert(
        resource: 'plans', recordId: plan.id, operation: 'create', payload: Value(payload), createdAt: DateTime.now()));
    await engine.push();
    expect(api.store['plans'], hasLength(1));
  });

  test('conflict: a newer server version wins over an older local edit', () async {
    final plan = await savePlan('Shared');
    await engine.push();
    // Another device saved a newer version.
    api.store['plans']![plan.id] = {
      ...api.store['plans']![plan.id]!,
      'name': 'Edited on tablet',
      'updatedAt': DateTime.now().toUtc().add(const Duration(hours: 1)).toIso8601String(),
    };
    await savePlan('Edited on phone', existing: plan);

    final report = await engine.push();
    expect(report.conflicts, 1);
    expect(await ops(), isEmpty);
    expect((await plans.watch().first).single.name, 'Edited on tablet');
  });

  test('a rejected change is marked failed and does not block other changes', () async {
    await savePlan('Bad');
    await savePlan('Good');
    api.nextError = ApiException(ApiErrorKind.validation, 'Plan name is too long', statusCode: 400);

    final report = await engine.push();
    expect(report.failed, 1);
    expect(report.pushed, 1);
    final failed = (await ops()).single;
    expect(failed.lastError, 'Plan name is too long');
    expect(await db.sendableOps(), isEmpty, reason: 'permanently failed ops are not retried automatically');
  });

  test('pull merges server data without overwriting unsent local changes', () async {
    final local = await savePlan('Mine, not synced yet');
    final synced = await savePlan('Synced earlier');
    await db.delete(db.pendingOps).go();
    await (db.update(db.workoutPlans)..where((p) => p.id.equals(synced.id))).write(const WorkoutPlansCompanion(synced: Value(true)));
    await db.enqueue('plans', local.id, 'create', {}); // local still pending

    final now = DateTime.now().toUtc().toIso8601String();
    api.store['plans'] = {
      'srv-1': {
        'id': 'srv-1', 'name': 'From another device', 'category': 'YOGA', 'difficulty': 'BEGINNER',
        'durationMinutes': 20, 'exercises': [], 'createdAt': now, 'updatedAt': now,
      },
    };
    await plans.pull(api);

    final names = (await plans.watch().first).map((p) => p.name).toSet();
    expect(names, contains('From another device'));
    expect(names, contains('Mine, not synced yet'), reason: 'pending local record is kept');
    expect(names, isNot(contains('Synced earlier')), reason: 'deleted on the server, so removed locally');
  });

  test('clearing optional fields clears them locally, by editing and by pulling', () async {
    Future<WorkoutSession> edit({WorkoutSession? existing, int? calories, String? notes}) async {
      await sessions.upsert(
          existing: existing, workoutType: 'RUNNING', durationMinutes: 30, calories: calories,
          performedAt: DateTime(2026, 11, 23, 7), notes: notes);
      return (await sessions.watchAll().first).single;
    }

    var s = await edit(calories: 300, notes: 'old');
    s = await edit(existing: s, notes: '');
    expect(s.calories, isNull);
    expect(s.notes, isNull);

    s = await edit(existing: s, calories: 250, notes: 'again');
    await engine.push();
    // Cleared on another device.
    api.store['sessions']![s.id] = {...api.store['sessions']![s.id]!, 'calories': null, 'notes': null};
    await sessions.pull(api);
    s = (await sessions.watchAll().first).single;
    expect(s.calories, isNull);
    expect(s.notes, isNull);
  });

  test('a plan is sent before the session that refers to it, even when the plan was edited last', () async {
    final plan = await savePlan('Legs');
    await sessions.upsert(
        plan: plan, workoutType: 'STRENGTH', durationMinutes: 30, performedAt: DateTime(2026, 11, 23, 7));
    await savePlan('Legs v2', existing: plan);

    await engine.push();
    expect(api.calls, ['PUT plans/${plan.id}', startsWith('POST sessions')]);
  });

  test('an edit made while the record is uploading is kept and sent next', () async {
    final plan = await savePlan('First');
    api.duringPost = () async {
      api.duringPost = null;
      await savePlan('Second', existing: plan);
    };
    await engine.push();
    expect((await plans.watch().first).single.name, 'Second', reason: 'the reply must not overwrite it');
    expect((await ops()).single.operation, 'update');

    await engine.push();
    expect(api.store['plans']!.values.single['name'], 'Second');
    expect(await ops(), isEmpty);
  });

  test('server errors never park a change', () async {
    await savePlan('Keep me');
    for (var i = 0; i < 7; i++) {
      api.nextError = ApiException(ApiErrorKind.server, 'down', statusCode: 503);
      await expectLater(engine.push(), throwsA(isA<ApiException>()));
    }
    expect(await db.sendableOps(), hasLength(1));
    expect((await engine.push()).pushed, 1);
  });

  test('a 200 reply that is not JSON keeps the change queued', () async {
    await savePlan('Behind a login page');
    final dio = Dio(BaseOptions(baseUrl: 'http://test/api/'))..httpClientAdapter = _PortalAdapter();
    final portal = ApiClient(token: () => null, onUnauthorized: () {}, dio: dio);

    await expectLater(SyncEngine(db, portal, [plans]).push(),
        throwsA(isA<ApiException>().having((e) => e.isTransient, 'isTransient', isTrue)));
    expect(await db.sendableOps(), hasLength(1));
    expect((await plans.watch().first).single.synced, isFalse);
  });

  test('discarding a rejected create removes the local record on the next pull', () async {
    await savePlan('Bad');
    api.nextError = ApiException(ApiErrorKind.validation, 'Plan name is too long', statusCode: 400);
    await engine.push();
    await plans.pull(api);
    expect(await plans.watch().first, hasLength(1), reason: 'kept until the user decides');

    await db.removeOp((await ops()).single.id); // "Discard this change"
    await plans.pull(api);
    expect(await plans.watch().first, isEmpty);
  });
}
