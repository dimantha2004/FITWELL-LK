import 'package:flutter/material.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import 'progress_ring.dart';

/// Dashboard card: today's minutes, workouts, calories and streak.
class WorkoutSummaryCard extends StatelessWidget {
  const WorkoutSummaryCard({
    super.key,
    required this.minutes,
    required this.workouts,
    required this.calories,
    required this.streak,
    this.dailyTargetMinutes = 30,
    this.onTap,
  });

  final int minutes;
  final int workouts;
  final int calories;
  final int streak;
  final int dailyTargetMinutes;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    const onDark = Colors.white;
    return Material(
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.primary, Color(0xFF14B8A6)],
            ),
          ),
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            ProgressRing(
              value: minutes / dailyTargetMinutes,
              color: Colors.white,
              size: 112,
              strokeWidth: 11,
              semanticsLabel: 'Active minutes today',
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('$minutes', style: t.headlineSmall?.copyWith(color: onDark)),
                Text('of $dailyTargetMinutes min', style: t.labelSmall?.copyWith(color: onDark.withValues(alpha: 0.85))),
              ]),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text("Today's activity", style: t.titleMedium?.copyWith(color: onDark)),
                const SizedBox(height: 10),
                _line(Icons.fitness_center, workouts == 1 ? '1 workout' : '$workouts workouts', t),
                _line(Icons.timer_outlined, formatMinutes(minutes), t),
                _line(Icons.local_fire_department_outlined, '$calories kcal', t),
                _line(Icons.bolt, streak == 0 ? 'Start a streak today' : '$streak-day streak', t),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text, TextTheme t) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.9)),
          const SizedBox(width: 8),
          Flexible(child: Text(text, style: t.bodyMedium?.copyWith(color: Colors.white))),
        ]),
      );
}
