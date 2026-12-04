import 'package:fitwell_app/core/theme.dart';
import 'package:fitwell_app/core/validators.dart';
import 'package:fitwell_app/data/local/database.dart';
import 'package:fitwell_app/domain/stats.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 11, 25, 18); // a Wednesday

WorkoutSession session(DateTime at, int minutes, {int? kcal}) => WorkoutSession(
    id: '$at-$minutes', workoutType: 'RUNNING', durationMinutes: minutes, calories: kcal, performedAt: at,
    createdAt: at, updatedAt: at, synced: true);

HydrationRecord water(DateTime at, int ml) => HydrationRecord(
    id: '$at-$ml', amountMl: ml, drinkType: 'WATER', loggedAt: at, createdAt: at, updatedAt: at, synced: true);

WellnessRecord weight(DateTime day, double kg) => WellnessRecord(
    id: '$day', entryDate: day, weightKg: kg, mood: 3, createdAt: day, updatedAt: day, synced: true);

FitnessGoal goal(String type, double target, {double current = 0}) => FitnessGoal(
    id: type, title: type, goalType: type, targetValue: target, currentValue: current, unit: 'x',
    startDate: DateTime(2026, 11, 1), targetDate: DateTime(2026, 11, 30),
    createdAt: today, updatedAt: today, synced: true);

void main() {
  group('activity statistics', () {
    final sessions = [
      session(DateTime(2026, 11, 25, 7), 30, kcal: 250),
      session(DateTime(2026, 11, 24, 7), 45),
      session(DateTime(2026, 11, 23, 7), 20), // Monday
      session(DateTime(2026, 11, 20, 7), 60), // previous week
    ];

    test('week activity is bucketed Monday..Sunday', () {
      final week = weekActivity(sessions, today: today);
      expect(week.map((d) => d.value).toList(), [20, 45, 30, 0, 0, 0, 0]);
      expect(week.first.day, DateTime(2026, 11, 23));
    });

    test('streak counts consecutive days ending today', () {
      expect(workoutStreak(sessions, today: today), 3);
      expect(workoutStreak(sessions, today: DateTime(2026, 11, 27)), 0);
    });

    test('summary totals workouts, minutes, calories and water-goal days', () {
      final s = summarise('wk', DateTime(2026, 11, 23), today,
          sessions: sessions,
          water: [water(DateTime(2026, 11, 23, 9), 2500), water(DateTime(2026, 11, 24, 9), 1000)],
          waterGoalMl: 2000);
      expect(s.workouts, 3);
      expect(s.minutes, 95);
      expect(s.calories, 250);
      expect(s.waterGoalDays, 1);
      expect(s.days, 3);
    });

    test('weekly guideline shows what is left, then that it is reached', () {
      expect(guidelineText(60), '90 min to the Sri Lankan guideline of 150 a week');
      expect(guidelineText(150), contains('reached'));
    });

    test('water is summed per day', () {
      final records = [water(DateTime(2026, 11, 25, 8), 250), water(DateTime(2026, 11, 25, 12), 500), water(DateTime(2026, 11, 24, 9), 900)];
      expect(waterOnDay(records, today), 750);
      expect(waterHistory(records, days: 2, today: today).map((d) => d.value), [900, 750]);
    });
  });

  group('goal progress', () {
    final sessions = [for (var d = 1; d <= 6; d++) session(DateTime(2026, 11, d, 7), 40)];

    test('session goal counts workouts in the date range', () {
      final p = goalProgress(goal('SESSIONS', 12), sessions: sessions, water: const [], wellness: const [], waterGoalMl: 2000, today: today);
      expect(p.current, 6);
      expect(p.percent, 50);
      expect(p.status, GoalStatus.active);
    });

    test('active minutes goal completes when the target is reached', () {
      final p = goalProgress(goal('ACTIVE_MINUTES', 200), sessions: sessions, water: const [], wellness: const [], waterGoalMl: 2000, today: today);
      expect(p.current, 240);
      expect(p.fraction, 1.0);
      expect(p.status, GoalStatus.completed);
    });

    test('hydration goal counts the days that reached the water goal', () {
      final p = goalProgress(goal('HYDRATION_DAYS', 4),
          sessions: const [],
          water: [
            water(DateTime(2026, 11, 2, 8), 1500), water(DateTime(2026, 11, 2, 18), 600), // 2100: reached
            water(DateTime(2026, 11, 3, 8), 1900), // missed
            water(DateTime(2026, 10, 31, 8), 2500), // before the goal started
          ],
          wellness: const [],
          waterGoalMl: 2000,
          today: today);
      expect(p.current, 1);
      expect(p.percent, 25);
    });

    test('weight loss goal measures progress from the starting weight', () {
      final p = goalProgress(goal('WEIGHT', 70),
          sessions: const [],
          water: const [],
          wellness: [weight(DateTime(2026, 10, 30), 80), weight(DateTime(2026, 11, 20), 75)],
          waterGoalMl: 2000,
          today: today);
      expect(p.current, 75);
      expect(p.percent, 50);
    });

    test('custom goal uses manual progress and becomes overdue after the target date', () {
      final p = goalProgress(goal('CUSTOM', 100, current: 30),
          sessions: const [], water: const [], wellness: const [], waterGoalMl: 2000, today: DateTime(2026, 12, 5));
      expect(p.percent, 30);
      expect(p.status, GoalStatus.overdue);
    });
  });

  group('validators', () {
    test('email', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('nope'), isNotNull);
      expect(Validators.email('dimantha@fitwell.lk'), isNull);
    });

    test('length limits match the server', () {
      expect(Validators.email('${'a' * 146}@b.lk'), 'Email is too long');
      expect(Validators.required('x' * 101, 'Exercise name', max: 100), 'Exercise name is too long');
      expect(Validators.required('x' * 100, 'Exercise name', max: 100), isNull);
    });

    test('password needs 8+ chars with a letter and a number', () {
      expect(Validators.password('short1'), isNotNull);
      expect(Validators.password('allletters'), isNotNull);
      expect(Validators.password('secret123'), isNull);
    });

    test('numeric ranges and optional fields', () {
      expect(Validators.intRange('0', 1, 600), isNotNull);
      expect(Validators.intRange('abc', 1, 600), 'Enter a whole number');
      expect(Validators.intRange('', 0, 5000, optional: true), isNull);
      expect(Validators.doubleRange('24.5', 0, 24, field: 'Sleep'), 'Sleep must be between 0 and 24');
      expect(Validators.doubleRange('7.5', 0, 24), isNull);
      expect(Validators.doubleRange('NaN', 0, 24), 'Enter a number');
      expect(Validators.doubleRange('Infinity', 0, 24), 'Enter a number');
    });
  });

  test('white text on every accent used for buttons has a contrast of at least 4.5:1', () {
    for (final c in [AppColors.primary, AppColors.water, AppColors.wellness, AppColors.goals, AppColors.danger]) {
      expect(1.05 / (c.computeLuminance() + 0.05), greaterThanOrEqualTo(4.5), reason: '$c');
    }
  });
}
