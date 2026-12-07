import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums.dart';
import '../../../core/formatters.dart';
import '../../../core/theme.dart';
import '../../../domain/stats.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../../state/sync_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/progress_ring.dart';
import '../../widgets/sync_status.dart';
import '../../widgets/weekly_activity_chart.dart';
import '../../widgets/workout_summary_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 17 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final data = ref.watch(dashboardProvider);
    final water = ref.watch(todayHydrationProvider);
    final goals = ref.watch(goalProgressProvider).where((g) => g.status == GoalStatus.active).take(2).toList();
    final loading = ref.watch(sessionsProvider).isLoading || ref.watch(hydrationProvider).isLoading;
    final t = Theme.of(context).textTheme;
    final name = (profile?.firstName.isNotEmpty ?? false) ? profile!.firstName : 'there';

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${_greeting()} · ${formatDate(DateTime.now())}',
              style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          Text(name, style: t.titleLarge, maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          const SyncStatusBadge(),
          IconButton(
            tooltip: 'Profile & settings',
            onPressed: () => context.push('/profile'),
            icon: CircleAvatar(
              radius: 16,
              backgroundColor: AppColors.primary,
              child: Text(name.characters.first.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 14)),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator.adaptive(
              onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  WorkoutSummaryCard(
                    minutes: data.todayMinutes,
                    workouts: data.todayWorkouts,
                    calories: data.todayCalories,
                    streak: data.streak,
                    onTap: () => context.go('/workouts?tab=1'),
                  ),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Expanded(child: _HydrationMini(water: water)),
                      const SizedBox(width: 12),
                      Expanded(child: _WellnessMini(data: data)),
                    ]),
                  ),
                  const SectionHeader('Quick actions'),
                  _QuickActions(),
                  SectionHeader('This week', action: 'History', onAction: () => context.go('/workouts?tab=1')),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                      child: Column(children: [
                        Row(children: [
                          Expanded(child: _MiniStat('${data.weekSummary.workouts}', 'workouts')),
                          Expanded(child: _MiniStat(formatMinutes(data.weekSummary.minutes), 'active')),
                          Expanded(child: _MiniStat('${data.weekSummary.waterGoalDays}/${data.weekSummary.days}', 'water goal days')),
                        ]),
                        const SizedBox(height: 12),
                        ActivityBarChart(values: data.week, color: AppColors.primary),
                        const SizedBox(height: 4),
                        Text(guidelineText(data.weekSummary.minutes), style: t.bodySmall, textAlign: TextAlign.center),
                      ]),
                    ),
                  ),
                  SectionHeader('Goals', action: 'See all', onAction: () => context.go('/goals')),
                  if (goals.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.flag_outlined, color: AppColors.goals),
                        title: const Text('No active goals'),
                        subtitle: const Text('Set a goal to track your progress'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/goals/new'),
                      ),
                    )
                  else
                    for (final g in goals)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: GoalProgressCard(progress: g, compact: true, onTap: () => context.go('/goals')),
                      ),
                  const SectionHeader('Recent activity'),
                  if (data.recent.isEmpty)
                    const Card(
                      child: ListTile(
                        leading: Icon(Icons.history),
                        title: Text('Nothing logged yet'),
                        subtitle: Text('Your workouts, water and journal entries will appear here'),
                      ),
                    )
                  else
                    Card(
                      child: Column(children: [
                        for (final item in data.recent) _RecentTile(item),
                      ]),
                    ),
                ],
              ),
            ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        Text(label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);
}

class _HydrationMini extends ConsumerWidget {
  const _HydrationMini({required this.water});
  final TodayHydration water;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/water'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.water_drop, color: AppColors.water, size: 18),
              const SizedBox(width: 6),
              Text('Hydration', style: t.titleSmall),
            ]),
            const SizedBox(height: 10),
            Center(
              child: ProgressRing(
                value: water.fraction,
                color: AppColors.water,
                size: 84,
                strokeWidth: 9,
                semanticsLabel: 'Water today',
                child: Text('${(water.fraction * 100).round()}%', style: t.titleMedium),
              ),
            ),
            const SizedBox(height: 8),
            Center(child: Text('${formatMl(water.totalMl)} / ${formatMl(water.goalMl)}', style: t.bodySmall)),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                onPressed: () async {
                  await ref.read(hydrationRepositoryProvider).upsert(
                      amountMl: 250, drinkType: DrinkType.water.api, loggedAt: DateTime.now());
                  if (context.mounted) showSnack(context, 'Added 250 ml of water');
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('250 ml'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _WellnessMini extends StatelessWidget {
  const _WellnessMini({required this.data});
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final w = data.latestWellness;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/journal'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.self_improvement, color: AppColors.wellness, size: 18),
              const SizedBox(width: 6),
              Text('Wellness', style: t.titleSmall),
            ]),
            const SizedBox(height: 10),
            if (w == null) ...[
              const Spacer(),
              Center(child: Text('No journal entries yet', style: t.bodySmall, textAlign: TextAlign.center)),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                  onPressed: () => context.push('/journal/new'),
                  child: const Text('Add entry'),
                ),
              ),
            ] else ...[
              Center(child: Text(moodEmojis[w.mood - 1], style: const TextStyle(fontSize: 40))),
              Center(child: Text('${moodLabels[w.mood - 1]} mood', style: t.bodySmall)),
              const SizedBox(height: 10),
              _row(Icons.bedtime_outlined, w.sleepHours == null ? '–' : '${formatNumber(w.sleepHours!)} h sleep', t),
              _row(Icons.monitor_weight_outlined, w.weightKg == null ? '–' : '${formatNumber(w.weightKg!)} kg', t),
              _row(Icons.event, formatDay(w.entryDate), t),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _row(IconData i, String s, TextTheme t) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Icon(i, size: 15, color: AppColors.wellness),
          const SizedBox(width: 6),
          Expanded(child: Text(s, style: t.bodySmall, overflow: TextOverflow.ellipsis)),
        ]),
      );
}

class _QuickActions extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final actions = [
      (Icons.add_task, 'Log workout', AppColors.primary, () => context.push('/sessions/new')),
      (Icons.list_alt, 'New plan', AppColors.energy, () => context.push('/plans/new')),
      (Icons.edit_note, 'Journal', AppColors.wellness, () => context.push('/journal/new')),
      (Icons.flag, 'New goal', AppColors.goals, () => context.push('/goals/new')),
    ];
    return Row(children: [
      for (final (icon, label, color, onTap) in actions)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Material(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Column(children: [
                    Icon(icon, color: color),
                    const SizedBox(height: 6),
                    Text(label, style: Theme.of(context).textTheme.labelSmall, maxLines: 1),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile(this.item);
  final ActivityItem item;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (item.kind) {
      'workout' => (Icons.fitness_center, AppColors.primary),
      'water' => (Icons.water_drop, AppColors.water),
      _ => (Icons.self_improvement, AppColors.wellness),
    };
    return ListTile(
      leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.12), child: Icon(icon, color: color, size: 20)),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(item.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text('${formatDay(item.time)}\n${formatTime(item.time)}',
          textAlign: TextAlign.right, style: Theme.of(context).textTheme.labelSmall),
    );
  }
}
