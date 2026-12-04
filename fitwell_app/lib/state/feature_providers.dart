import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/enums.dart';
import '../core/formatters.dart';
import '../data/local/database.dart';
import '../data/repositories/profile_repository.dart';
import '../domain/stats.dart';
import 'core_providers.dart';

final profileProvider = StreamProvider<Profile>((ref) => ref.watch(profileRepositoryProvider).watch());

int _waterGoal(Ref ref) =>
    ref.watch(profileProvider).value?.dailyWaterGoalMl ?? ProfileRepository.defaultWaterGoal;

class PlanFilter {
  const PlanFilter({this.query = '', this.difficulty});
  final String query;
  final Difficulty? difficulty;
}

class PlanFilterNotifier extends Notifier<PlanFilter> {
  @override
  PlanFilter build() => const PlanFilter();

  void setQuery(String q) => state = PlanFilter(query: q, difficulty: state.difficulty);
  void setDifficulty(Difficulty? d) => state = PlanFilter(query: state.query, difficulty: d);
}

final planFilterProvider = NotifierProvider<PlanFilterNotifier, PlanFilter>(PlanFilterNotifier.new);

final filteredPlansProvider = StreamProvider<List<WorkoutPlan>>((ref) {
  final f = ref.watch(planFilterProvider);
  return ref.watch(planRepositoryProvider).watch(query: f.query, difficulty: f.difficulty?.api);
});

final allPlansProvider = StreamProvider<List<WorkoutPlan>>((ref) => ref.watch(planRepositoryProvider).watch());

final planByIdProvider =
    StreamProvider.family<WorkoutPlan?, String>((ref, id) => ref.watch(planRepositoryProvider).watchOne(id));

final sessionsProvider = StreamProvider<List<WorkoutSession>>((ref) => ref.watch(sessionRepositoryProvider).watchAll());
final hydrationProvider =
    StreamProvider<List<HydrationRecord>>((ref) => ref.watch(hydrationRepositoryProvider).watchAll());
final wellnessProvider = StreamProvider<List<WellnessRecord>>((ref) => ref.watch(wellnessRepositoryProvider).watchAll());
final goalsProvider = StreamProvider<List<FitnessGoal>>((ref) => ref.watch(goalRepositoryProvider).watchAll());

/// The device clock, so that tests can move the date.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today's date; updates at midnight and when the app is reopened.
final todayProvider = NotifierProvider<TodayNotifier, DateTime>(TodayNotifier.new);

class TodayNotifier extends Notifier<DateTime> {
  Timer? _midnight;

  @override
  DateTime build() {
    final lifecycle = AppLifecycleListener(onResume: _refresh);
    ref.onDispose(() {
      lifecycle.dispose();
      _midnight?.cancel();
    });
    _scheduleMidnight();
    return dateOnly(ref.read(clockProvider)());
  }

  void _refresh() {
    state = dateOnly(ref.read(clockProvider)());
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    final now = ref.read(clockProvider)();
    _midnight?.cancel();
    _midnight = Timer(DateTime(now.year, now.month, now.day + 1).difference(now), _refresh);
  }
}

final goalProgressProvider = Provider<List<GoalProgress>>((ref) {
  final sessions = ref.watch(sessionsProvider).value ?? const [];
  final water = ref.watch(hydrationProvider).value ?? const [];
  final wellness = ref.watch(wellnessProvider).value ?? const [];
  final goals = ref.watch(goalsProvider).value ?? const [];
  final waterGoal = _waterGoal(ref);
  final today = ref.watch(todayProvider);
  return [
    for (final g in goals)
      goalProgress(g, sessions: sessions, water: water, wellness: wellness, waterGoalMl: waterGoal, today: today)
  ];
});

class TodayHydration {
  const TodayHydration({required this.totalMl, required this.goalMl, required this.entries});
  final int totalMl;
  final int goalMl;
  final List<HydrationRecord> entries;
  double get fraction => goalMl == 0 ? 0 : (totalMl / goalMl).clamp(0.0, 1.0);
}

final todayHydrationProvider = Provider<TodayHydration>((ref) {
  final all = ref.watch(hydrationProvider).value ?? const [];
  final today = ref.watch(todayProvider);
  return TodayHydration(
    totalMl: waterOnDay(all, today),
    goalMl: _waterGoal(ref),
    entries: all.where((r) => dateOnly(r.loggedAt.toLocal()) == today).toList(),
  );
});

class DashboardData {
  const DashboardData({
    required this.todayWorkouts,
    required this.todayMinutes,
    required this.todayCalories,
    required this.week,
    required this.weekSummary,
    required this.streak,
    required this.latestWellness,
    required this.recent,
  });

  final int todayWorkouts;
  final int todayMinutes;
  final int todayCalories;
  final List<DayValue> week;
  final PeriodSummary weekSummary;
  final int streak;
  final WellnessRecord? latestWellness;
  final List<ActivityItem> recent;
}

/// One line in the "recent activity" feed (workout, water or journal entry).
class ActivityItem {
  const ActivityItem(this.kind, this.title, this.subtitle, this.time);
  final String kind; // workout | water | wellness
  final String title;
  final String subtitle;
  final DateTime time;
}

final dashboardProvider = Provider<DashboardData>((ref) {
  final sessions = ref.watch(sessionsProvider).value ?? const [];
  final water = ref.watch(hydrationProvider).value ?? const [];
  final wellness = ref.watch(wellnessProvider).value ?? const [];
  final today = ref.watch(todayProvider);
  final todays = sessions.where((s) => dateOnly(s.performedAt.toLocal()) == today).toList();

  final recent = <ActivityItem>[
    for (final s in sessions.take(5))
      ActivityItem('workout', WorkoutCategory.fromApi(s.workoutType).label,
          '${formatMinutes(s.durationMinutes)}${s.planName != null ? ' · ${s.planName}' : ''}', s.performedAt),
    for (final w in water.take(5))
      ActivityItem('water', '${DrinkType.fromApi(w.drinkType).label} · ${formatMl(w.amountMl)}', 'Hydration',
          w.loggedAt),
    for (final w in wellness.take(3))
      ActivityItem('wellness', 'Journal: ${moodLabels[w.mood - 1]} mood',
          [if (w.sleepHours != null) '${formatNumber(w.sleepHours!)}h sleep', if (w.weightKg != null) '${formatNumber(w.weightKg!)} kg']
              .join(' · '),
          w.updatedAt),
  ]..sort((a, b) => b.time.compareTo(a.time));

  return DashboardData(
    todayWorkouts: todays.length,
    todayMinutes: todays.fold(0, (a, s) => a + s.durationMinutes),
    todayCalories: todays.fold(0, (a, s) => a + (s.calories ?? 0)),
    week: weekActivity(sessions, today: today),
    weekSummary: summarise('This week', startOfWeek(today), today,
        sessions: sessions, water: water, waterGoalMl: _waterGoal(ref)),
    streak: workoutStreak(sessions, today: today),
    latestWellness: wellness.isEmpty ? null : wellness.first,
    recent: recent.take(6).toList(),
  );
});
