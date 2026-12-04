import 'package:drift/drift.dart';

import '../local/database.dart';
import 'synced_repository.dart';

class PlanRepository extends SyncedRepository<$WorkoutPlansTable, WorkoutPlan> {
  PlanRepository(super.db, super.onLocalChange);

  @override
  String get resource => 'plans';
  @override
  $WorkoutPlansTable get table => db.workoutPlans;
  @override
  String idOf(WorkoutPlan row) => row.id;

  /// Search and filter in SQLite, so it works offline.
  Stream<List<WorkoutPlan>> watch({String query = '', String? difficulty}) {
    final q = db.select(db.workoutPlans);
    final text = query.trim().toLowerCase();
    if (text.isNotEmpty) {
      q.where((p) => p.name.lower().contains(text) | p.description.lower().contains(text));
    }
    if (difficulty != null) q.where((p) => p.difficulty.equals(difficulty));
    q.orderBy([(p) => OrderingTerm.desc(p.updatedAt)]);
    return q.watch();
  }

  Stream<WorkoutPlan?> watchOne(String id) =>
      (db.select(db.workoutPlans)..where((p) => p.id.equals(id))).watchSingleOrNull();

  Future<void> upsert({
    WorkoutPlan? existing,
    required String name,
    String? description,
    required String category,
    required String difficulty,
    required int durationMinutes,
    required List<Exercise> exercises,
  }) {
    final now = DateTime.now().toUtc();
    return save(
      WorkoutPlan(
        id: existing?.id ?? newId(),
        name: name.trim(),
        description: (description?.trim().isEmpty ?? true) ? null : description!.trim(),
        category: category,
        difficulty: difficulty,
        durationMinutes: durationMinutes,
        exercises: exercises,
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        synced: false,
      ),
      isNew: existing == null,
    );
  }

  @override
  Map<String, dynamic> toJson(WorkoutPlan p) => {
        'id': p.id,
        'name': p.name,
        'description': p.description,
        'category': p.category,
        'difficulty': p.difficulty,
        'durationMinutes': p.durationMinutes,
        'exercises': p.exercises.map((e) => e.toJson()).toList(),
        'updatedAt': instant(p.updatedAt),
      };

  @override
  Insertable<WorkoutPlan> fromJson(Map<String, dynamic> j) => WorkoutPlan(
        id: j['id'],
        name: j['name'],
        description: j['description'],
        category: j['category'],
        difficulty: j['difficulty'],
        durationMinutes: (j['durationMinutes'] as num).toInt(),
        exercises: (j['exercises'] as List? ?? []).map((e) => Exercise.fromJson(e)).toList(),
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        synced: true,
      );
}

class SessionRepository extends SyncedRepository<$WorkoutSessionsTable, WorkoutSession> {
  SessionRepository(super.db, super.onLocalChange);

  @override
  String get resource => 'sessions';
  @override
  $WorkoutSessionsTable get table => db.workoutSessions;
  @override
  String idOf(WorkoutSession row) => row.id;

  Stream<List<WorkoutSession>> watchAll() =>
      (db.select(db.workoutSessions)..orderBy([(s) => OrderingTerm.desc(s.performedAt)])).watch();

  Future<void> upsert({
    WorkoutSession? existing,
    WorkoutPlan? plan,
    required String workoutType,
    required int durationMinutes,
    int? calories,
    required DateTime performedAt,
    String? notes,
  }) {
    final now = DateTime.now().toUtc();
    return save(
      WorkoutSession(
        id: existing?.id ?? newId(),
        planId: plan?.id,
        planName: plan?.name,
        workoutType: workoutType,
        durationMinutes: durationMinutes,
        calories: calories,
        performedAt: performedAt.toUtc(),
        notes: (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        synced: false,
      ),
      isNew: existing == null,
    );
  }

  @override
  Map<String, dynamic> toJson(WorkoutSession s) => {
        'id': s.id,
        'planId': s.planId,
        'workoutType': s.workoutType,
        'durationMinutes': s.durationMinutes,
        'calories': s.calories,
        'performedAt': instant(s.performedAt),
        'notes': s.notes,
        'updatedAt': instant(s.updatedAt),
      };

  @override
  Insertable<WorkoutSession> fromJson(Map<String, dynamic> j) => WorkoutSession(
        id: j['id'],
        planId: j['planId'],
        planName: j['planName'],
        workoutType: j['workoutType'],
        durationMinutes: (j['durationMinutes'] as num).toInt(),
        calories: (j['calories'] as num?)?.toInt(),
        performedAt: parseInstant(j['performedAt']),
        notes: j['notes'],
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        synced: true,
      );
}

class HydrationRepository extends SyncedRepository<$HydrationRecordsTable, HydrationRecord> {
  HydrationRepository(super.db, super.onLocalChange);

  @override
  String get resource => 'hydration';
  @override
  $HydrationRecordsTable get table => db.hydrationRecords;
  @override
  String idOf(HydrationRecord row) => row.id;

  Stream<List<HydrationRecord>> watchAll() =>
      (db.select(db.hydrationRecords)..orderBy([(h) => OrderingTerm.desc(h.loggedAt)])).watch();

  Future<void> upsert({
    HydrationRecord? existing,
    required int amountMl,
    required String drinkType,
    required DateTime loggedAt,
  }) {
    final now = DateTime.now().toUtc();
    return save(
      HydrationRecord(
        id: existing?.id ?? newId(),
        amountMl: amountMl,
        drinkType: drinkType,
        loggedAt: loggedAt.toUtc(),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        synced: false,
      ),
      isNew: existing == null,
    );
  }

  @override
  Map<String, dynamic> toJson(HydrationRecord h) => {
        'id': h.id,
        'amountMl': h.amountMl,
        'drinkType': h.drinkType,
        'loggedAt': instant(h.loggedAt),
        'updatedAt': instant(h.updatedAt),
      };

  @override
  Insertable<HydrationRecord> fromJson(Map<String, dynamic> j) => HydrationRecord(
        id: j['id'],
        amountMl: (j['amountMl'] as num).toInt(),
        drinkType: j['drinkType'],
        loggedAt: parseInstant(j['loggedAt']),
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        synced: true,
      );
}

class WellnessRepository extends SyncedRepository<$WellnessRecordsTable, WellnessRecord> {
  WellnessRepository(super.db, super.onLocalChange);

  @override
  String get resource => 'wellness';
  @override
  $WellnessRecordsTable get table => db.wellnessRecords;
  @override
  String idOf(WellnessRecord row) => row.id;

  Stream<List<WellnessRecord>> watchAll() => (db.select(db.wellnessRecords)
        ..orderBy([(w) => OrderingTerm.desc(w.entryDate), (w) => OrderingTerm.desc(w.updatedAt)]))
      .watch();

  Future<void> upsert({
    WellnessRecord? existing,
    required DateTime entryDate,
    double? weightKg,
    double? sleepHours,
    required int mood,
    String? notes,
  }) {
    final now = DateTime.now().toUtc();
    return save(
      WellnessRecord(
        id: existing?.id ?? newId(),
        entryDate: DateTime(entryDate.year, entryDate.month, entryDate.day),
        weightKg: weightKg,
        sleepHours: sleepHours,
        mood: mood,
        notes: (notes?.trim().isEmpty ?? true) ? null : notes!.trim(),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        synced: false,
      ),
      isNew: existing == null,
    );
  }

  @override
  Map<String, dynamic> toJson(WellnessRecord w) => {
        'id': w.id,
        'entryDate': localDate(w.entryDate),
        'weightKg': w.weightKg,
        'sleepHours': w.sleepHours,
        'mood': w.mood,
        'notes': w.notes,
        'updatedAt': instant(w.updatedAt),
      };

  @override
  Insertable<WellnessRecord> fromJson(Map<String, dynamic> j) => WellnessRecord(
        id: j['id'],
        entryDate: parseLocalDate(j['entryDate']),
        weightKg: (j['weightKg'] as num?)?.toDouble(),
        sleepHours: (j['sleepHours'] as num?)?.toDouble(),
        mood: (j['mood'] as num).toInt(),
        notes: j['notes'],
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        synced: true,
      );
}

class GoalRepository extends SyncedRepository<$FitnessGoalsTable, FitnessGoal> {
  GoalRepository(super.db, super.onLocalChange);

  @override
  String get resource => 'goals';
  @override
  $FitnessGoalsTable get table => db.fitnessGoals;
  @override
  String idOf(FitnessGoal row) => row.id;

  Stream<List<FitnessGoal>> watchAll() =>
      (db.select(db.fitnessGoals)..orderBy([(g) => OrderingTerm.asc(g.targetDate)])).watch();

  Future<void> upsert({
    FitnessGoal? existing,
    required String title,
    required String goalType,
    required double targetValue,
    double currentValue = 0,
    required String unit,
    required DateTime startDate,
    required DateTime targetDate,
  }) {
    final now = DateTime.now().toUtc();
    return save(
      FitnessGoal(
        id: existing?.id ?? newId(),
        title: title.trim(),
        goalType: goalType,
        targetValue: targetValue,
        currentValue: currentValue,
        unit: unit.trim(),
        startDate: DateTime(startDate.year, startDate.month, startDate.day),
        targetDate: DateTime(targetDate.year, targetDate.month, targetDate.day),
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
        synced: false,
      ),
      isNew: existing == null,
    );
  }

  /// Manual progress update for CUSTOM goals.
  Future<void> setProgress(FitnessGoal goal, double value) =>
      save(goal.copyWith(currentValue: value, updatedAt: DateTime.now().toUtc(), synced: false), isNew: false);

  @override
  Map<String, dynamic> toJson(FitnessGoal g) => {
        'id': g.id,
        'title': g.title,
        'goalType': g.goalType,
        'targetValue': g.targetValue,
        'currentValue': g.currentValue,
        'unit': g.unit,
        'startDate': localDate(g.startDate),
        'targetDate': localDate(g.targetDate),
        'updatedAt': instant(g.updatedAt),
      };

  @override
  Insertable<FitnessGoal> fromJson(Map<String, dynamic> j) => FitnessGoal(
        id: j['id'],
        title: j['title'],
        goalType: j['goalType'],
        targetValue: (j['targetValue'] as num).toDouble(),
        currentValue: (j['currentValue'] as num).toDouble(),
        unit: j['unit'],
        startDate: parseLocalDate(j['startDate']),
        targetDate: parseLocalDate(j['targetDate']),
        createdAt: parseInstant(j['createdAt']),
        updatedAt: parseInstant(j['updatedAt']),
        synced: true,
      );
}
