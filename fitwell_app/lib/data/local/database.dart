import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// One exercise inside a workout plan (stored as JSON in the plan row).
class Exercise {
  const Exercise({required this.name, required this.sets, required this.reps, required this.restSeconds});

  final String name;
  final int sets;
  final int reps;
  final int restSeconds;

  Map<String, dynamic> toJson() => {'name': name, 'sets': sets, 'reps': reps, 'restSeconds': restSeconds};

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
        name: j['name'] as String,
        sets: (j['sets'] as num).toInt(),
        reps: (j['reps'] as num).toInt(),
        restSeconds: (j['restSeconds'] as num?)?.toInt() ?? 0,
      );
}

class ExerciseListConverter extends TypeConverter<List<Exercise>, String> {
  const ExerciseListConverter();

  @override
  List<Exercise> fromSql(String fromDb) =>
      (jsonDecode(fromDb) as List).map((e) => Exercise.fromJson(e as Map<String, dynamic>)).toList();

  @override
  String toSql(List<Exercise> value) => jsonEncode(value.map((e) => e.toJson()).toList());
}

// ---------------------------------------------------------------------------
// Feature tables. Every synchronised table has:
//   id        - UUID generated on the device (same id on the server)
//   updatedAt - last local modification, used for last-write-wins
//   synced    - false while the latest local change has not reached the server
// ---------------------------------------------------------------------------

class WorkoutPlans extends Table {
  TextColumn get id => text()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get description => text().nullable()();
  TextColumn get category => text()();
  TextColumn get difficulty => text()();
  IntColumn get durationMinutes => integer()();
  TextColumn get exercises => text().map(const ExerciseListConverter())();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class WorkoutSessions extends Table {
  TextColumn get id => text()();
  TextColumn get planId => text().nullable()();
  TextColumn get planName => text().nullable()();
  TextColumn get workoutType => text()();
  IntColumn get durationMinutes => integer()();
  IntColumn get calories => integer().nullable()();
  DateTimeColumn get performedAt => dateTime()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class HydrationRecords extends Table {
  TextColumn get id => text()();
  IntColumn get amountMl => integer()();
  TextColumn get drinkType => text()();
  DateTimeColumn get loggedAt => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class WellnessRecords extends Table {
  TextColumn get id => text()();
  DateTimeColumn get entryDate => dateTime()();
  RealColumn get weightKg => real().nullable()();
  RealColumn get sleepHours => real().nullable()();
  IntColumn get mood => integer()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class FitnessGoals extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get goalType => text()();
  RealColumn get targetValue => real()();
  RealColumn get currentValue => real()();
  TextColumn get unit => text()();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get targetDate => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Outbox: every local create/update/delete is recorded here in the same
/// transaction as the data change, then replayed against the API in order.
class PendingOps extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get resource => text()(); // API collection: plans, sessions, hydration, wellness, goals, users
  TextColumn get recordId => text()();
  TextColumn get operation => text()(); // create | update | delete
  TextColumn get payload => text().nullable()(); // JSON body for create/update
  IntColumn get attempts => integer().withDefault(const Constant(0))(); // above 0 = rejected by the server
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

@DriftDatabase(tables: [WorkoutPlans, WorkoutSessions, HydrationRecords, WellnessRecords, FitnessGoals, PendingOps])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'fitwell_lk'));

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement('CREATE INDEX idx_sessions_date ON workout_sessions (performed_at)');
          await customStatement('CREATE INDEX idx_hydration_date ON hydration_records (logged_at)');
          await customStatement('CREATE INDEX idx_ops_record ON pending_ops (resource, record_id)');
        },
      );

  // ---------------- outbox ----------------

  /// Records an operation. Older unsent operations for the same record are
  /// replaced, because only the latest state needs to reach the server.
  /// (They are deleted and a new row is inserted, never edited in place, so an
  /// operation that is being sent right now can't be confused with the new one.)
  Future<void> enqueue(String resource, String recordId, String operation, Map<String, dynamic>? payload) async {
    await (delete(pendingOps)..where((o) => o.resource.equals(resource) & o.recordId.equals(recordId))).go();
    await into(pendingOps).insert(PendingOpsCompanion.insert(
      resource: resource,
      recordId: recordId,
      operation: operation,
      payload: Value(payload == null ? null : jsonEncode(payload)),
      createdAt: DateTime.now().toUtc(),
    ));
  }

  /// Operations to send, oldest first. Plans go ahead of everything else because
  /// the server unlinks a session whose plan it has not received yet.
  Future<List<PendingOp>> sendableOps() =>
      (select(pendingOps)
            ..where((o) => o.attempts.equals(0))
            ..orderBy([(o) => OrderingTerm.desc(o.resource.equals('plans')), (o) => OrderingTerm.asc(o.id)]))
          .get();

  Future<Set<String>> pendingIds(String resource) async {
    final rows = await (select(pendingOps)..where((o) => o.resource.equals(resource))).get();
    return rows.map((r) => r.recordId).toSet();
  }

  Future<bool> hasPending(String resource, String recordId) async =>
      (await (select(pendingOps)..where((o) => o.resource.equals(resource) & o.recordId.equals(recordId)))
              .get())
          .isNotEmpty;

  Future<void> removeOp(int id) => (delete(pendingOps)..where((o) => o.id.equals(id))).go();

  /// The server rejected the operation: keep it, but do not send it again until the user retries.
  Future<void> markOpFailed(PendingOp op, String error) =>
      (update(pendingOps)..where((o) => o.id.equals(op.id)))
          .write(PendingOpsCompanion(attempts: Value(op.attempts + 1), lastError: Value(error)));

  Future<void> retryFailedOps() => update(pendingOps).write(const PendingOpsCompanion(attempts: Value(0)));

  Stream<List<PendingOp>> watchOps() => (select(pendingOps)..orderBy([(o) => OrderingTerm.asc(o.id)])).watch();

  /// Removes every user record, used on logout or when a different account signs in.
  Future<void> clearAll() => transaction(() async {
        for (final table in allTables) {
          await delete(table).go();
        }
      });
}
