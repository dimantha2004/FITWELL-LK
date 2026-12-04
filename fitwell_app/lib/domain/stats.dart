import '../core/enums.dart';
import '../core/formatters.dart';
import '../data/local/database.dart';

/// Pure calculations for the dashboard, hydration and goals screens.

int waterOnDay(List<HydrationRecord> records, DateTime day) {
  final d = dateOnly(day);
  return records
      .where((r) => dateOnly(r.loggedAt.toLocal()) == d)
      .fold(0, (sum, r) => sum + r.amountMl);
}

/// Total ml per day for the [days] days ending today (oldest first).
List<DayValue> waterHistory(List<HydrationRecord> records, {int days = 7, DateTime? today}) {
  final end = dateOnly(today ?? DateTime.now());
  final totals = <DateTime, int>{};
  for (final r in records) {
    final d = dateOnly(r.loggedAt.toLocal());
    totals[d] = (totals[d] ?? 0) + r.amountMl;
  }
  return [
    for (var i = days - 1; i >= 0; i--)
      DayValue(end.subtract(Duration(days: i)), (totals[end.subtract(Duration(days: i))] ?? 0).toDouble())
  ];
}

class DayValue {
  const DayValue(this.day, this.value);
  final DateTime day;
  final double value;
}

/// Workout minutes for each day Monday..Sunday of the week containing [today].
List<DayValue> weekActivity(List<WorkoutSession> sessions, {DateTime? today}) {
  final monday = startOfWeek(today ?? DateTime.now());
  final mins = List<double>.filled(7, 0);
  for (final s in sessions) {
    final diff = dateOnly(s.performedAt.toLocal()).difference(monday).inDays;
    if (diff >= 0 && diff < 7) mins[diff] += s.durationMinutes;
  }
  return [for (var i = 0; i < 7; i++) DayValue(monday.add(Duration(days: i)), mins[i])];
}

/// Number of consecutive days (ending today, or yesterday if nothing is logged yet today) with a workout.
int workoutStreak(List<WorkoutSession> sessions, {DateTime? today}) {
  final days = sessions.map((s) => dateOnly(s.performedAt.toLocal())).toSet();
  var cursor = dateOnly(today ?? DateTime.now());
  if (!days.contains(cursor)) cursor = cursor.subtract(const Duration(days: 1));
  var streak = 0;
  while (days.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

/// Active minutes a week advised by the Sri Lankan dietary guidelines (Ministry of Health, 2021): 150 to 300.
const weeklyGuidelineMinutes = 150;

String guidelineText(int minutes) => minutes >= weeklyGuidelineMinutes
    ? 'Sri Lankan guideline of $weeklyGuidelineMinutes active minutes a week reached'
    : '${weeklyGuidelineMinutes - minutes} min to the Sri Lankan guideline of $weeklyGuidelineMinutes a week';

class PeriodSummary {
  const PeriodSummary({
    required this.label,
    required this.start,
    required this.workouts,
    required this.minutes,
    required this.calories,
    required this.waterGoalDays,
    required this.days,
  });

  final String label;
  final DateTime start;
  final int workouts;
  final int minutes;
  final int calories;
  final int waterGoalDays;
  final int days;
}

/// Summary for the inclusive date range [from, to].
PeriodSummary summarise(
  String label,
  DateTime from,
  DateTime to, {
  required List<WorkoutSession> sessions,
  required List<HydrationRecord> water,
  required int waterGoalMl,
}) {
  final start = dateOnly(from), end = dateOnly(to);
  bool inRange(DateTime d) {
    final x = dateOnly(d.toLocal());
    return !x.isBefore(start) && !x.isAfter(end);
  }

  final inPeriod = sessions.where((s) => inRange(s.performedAt)).toList();
  final dailyWater = <DateTime, int>{};
  for (final r in water.where((r) => inRange(r.loggedAt))) {
    final d = dateOnly(r.loggedAt.toLocal());
    dailyWater[d] = (dailyWater[d] ?? 0) + r.amountMl;
  }
  return PeriodSummary(
    label: label,
    start: start,
    workouts: inPeriod.length,
    minutes: inPeriod.fold(0, (a, s) => a + s.durationMinutes),
    calories: inPeriod.fold(0, (a, s) => a + (s.calories ?? 0)),
    waterGoalDays: dailyWater.values.where((v) => v >= waterGoalMl).length,
    days: end.difference(start).inDays + 1,
  );
}

/// Workout minutes per week for the last [count] weeks (oldest first).
List<DayValue> weeklyMinutes(List<WorkoutSession> sessions, {int count = 6, DateTime? today}) {
  final thisWeek = startOfWeek(today ?? DateTime.now());
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final start = thisWeek.subtract(Duration(days: 7 * i));
        final end = start.add(const Duration(days: 7));
        final mins = sessions
            .where((s) => !s.performedAt.toLocal().isBefore(start) && s.performedAt.toLocal().isBefore(end))
            .fold<int>(0, (a, s) => a + s.durationMinutes);
        return DayValue(start, mins.toDouble());
      }()
  ];
}

/// Workout minutes per calendar month for the last [count] months (oldest first).
List<DayValue> monthlyMinutes(List<WorkoutSession> sessions, {int count = 6, DateTime? today}) {
  final now = today ?? DateTime.now();
  return [
    for (var i = count - 1; i >= 0; i--)
      () {
        final start = DateTime(now.year, now.month - i, 1);
        final end = DateTime(start.year, start.month + 1, 1);
        final mins = sessions
            .where((s) => !s.performedAt.toLocal().isBefore(start) && s.performedAt.toLocal().isBefore(end))
            .fold<int>(0, (a, s) => a + s.durationMinutes);
        return DayValue(start, mins.toDouble());
      }()
  ];
}

enum GoalStatus { active, completed, overdue }

class GoalProgress {
  const GoalProgress({required this.goal, required this.current, required this.fraction, required this.status});

  final FitnessGoal goal;
  final double current;
  final double fraction; // 0..1
  final GoalStatus status;

  GoalType get type => GoalType.fromApi(goal.goalType);
  int get percent => (fraction * 100).round();

  int daysLeft(DateTime today) => dateOnly(goal.targetDate).difference(dateOnly(today)).inDays;
}

/// Works out how far a goal has progressed from the user's logged data.
GoalProgress goalProgress(
  FitnessGoal goal, {
  required List<WorkoutSession> sessions,
  required List<HydrationRecord> water,
  required List<WellnessRecord> wellness,
  required int waterGoalMl,
  DateTime? today,
}) {
  final now = dateOnly(today ?? DateTime.now());
  final start = dateOnly(goal.startDate), end = dateOnly(goal.targetDate);
  bool inRange(DateTime d) {
    final x = dateOnly(d.toLocal());
    return !x.isBefore(start) && !x.isAfter(end);
  }

  double current;
  double fraction;
  switch (GoalType.fromApi(goal.goalType)) {
    case GoalType.sessions:
      current = sessions.where((s) => inRange(s.performedAt)).length.toDouble();
      fraction = current / goal.targetValue;
    case GoalType.activeMinutes:
      current = sessions.where((s) => inRange(s.performedAt)).fold<int>(0, (a, s) => a + s.durationMinutes).toDouble();
      fraction = current / goal.targetValue;
    case GoalType.hydrationDays:
      current = summarise('', start, end, sessions: const [], water: water, waterGoalMl: waterGoalMl)
          .waterGoalDays
          .toDouble();
      fraction = current / goal.targetValue;
    case GoalType.weight:
      final weights = wellness.where((w) => w.weightKg != null).toList()
        ..sort((a, b) => a.entryDate.compareTo(b.entryDate));
      if (weights.isEmpty) {
        current = 0;
        fraction = 0;
        break;
      }
      // Baseline: the last weight on/before the start date, else the first one after it.
      final before = weights.where((w) => !dateOnly(w.entryDate).isAfter(start));
      final baseline = before.isNotEmpty ? before.last.weightKg! : weights.first.weightKg!;
      current = weights.last.weightKg!;
      final totalChange = baseline - goal.targetValue;
      fraction = totalChange == 0 ? (current == goal.targetValue ? 1 : 0) : (baseline - current) / totalChange;
    case GoalType.custom:
      current = goal.currentValue;
      fraction = current / goal.targetValue;
  }

  fraction = fraction.isNaN ? 0 : fraction.clamp(0.0, 1.0);
  final status = fraction >= 1
      ? GoalStatus.completed
      : (now.isAfter(end) ? GoalStatus.overdue : GoalStatus.active);
  return GoalProgress(goal: goal, current: current, fraction: fraction, status: status);
}
