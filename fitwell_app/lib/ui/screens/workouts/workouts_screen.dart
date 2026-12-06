import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums.dart';
import '../../../core/formatters.dart';
import '../../../core/theme.dart';
import '../../../data/local/database.dart';
import '../../../domain/stats.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../../state/sync_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/sync_status.dart';
import '../../widgets/weekly_activity_chart.dart';

/// Workouts tab: "Plans" (CRUD + search + filter) and "History" (logged sessions).
class WorkoutsScreen extends StatefulWidget {
  const WorkoutsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends State<WorkoutsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this, initialIndex: widget.initialTab)
    ..addListener(() {
      setState(() {});
      // Keep the URL in step, so the dashboard's "History" link still works after a manual tab switch.
      if (!_tabs.indexIsChanging && _tabs.index != widget.initialTab) context.go('/workouts?tab=${_tabs.index}');
    });

  @override
  void didUpdateWidget(WorkoutsScreen old) {
    super.didUpdateWidget(old);
    if (old.initialTab != widget.initialTab) _tabs.animateTo(widget.initialTab);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onPlans = _tabs.index == 0;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Workouts'),
        actions: const [SyncStatusBadge(), SizedBox(width: 12)],
        bottom: TabBar(controller: _tabs, tabs: const [
          Tab(icon: Icon(Icons.list_alt), text: 'Plans'),
          Tab(icon: Icon(Icons.history), text: 'History'),
        ]),
      ),
      body: TabBarView(controller: _tabs, children: const [_PlansTab(), _HistoryTab()]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'workouts-fab',
        onPressed: () => context.push(onPlans ? '/plans/new' : '/sessions/new'),
        icon: Icon(onPlans ? Icons.add : Icons.add_task),
        label: Text(onPlans ? 'New plan' : 'Log workout'),
      ),
    );
  }
}

class _PlansTab extends ConsumerStatefulWidget {
  const _PlansTab();

  @override
  ConsumerState<_PlansTab> createState() => _PlansTabState();
}

class _PlansTabState extends ConsumerState<_PlansTab> {
  late final _search = TextEditingController(text: ref.read(planFilterProvider).query);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(planFilterProvider);
    final plans = ref.watch(filteredPlansProvider);
    final notifier = ref.read(planFilterProvider.notifier);

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: TextField(
          controller: _search,
          onChanged: notifier.setQuery,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search plans',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: filter.query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: () {
                      _search.clear();
                      notifier.setQuery('');
                    },
                  ),
          ),
        ),
      ),
      SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: filter.difficulty == null,
              onSelected: (_) => notifier.setDifficulty(null),
            ),
            for (final d in Difficulty.values) ...[
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(d.label),
                selected: filter.difficulty == d,
                avatar: CircleAvatar(backgroundColor: d.color, radius: 5),
                onSelected: (sel) => notifier.setDifficulty(sel ? d : null),
              ),
            ],
          ],
        ),
      ),
      Expanded(
        child: plans.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorState(message: '$e'),
          data: (list) {
            if (list.isEmpty) {
              final filtering = filter.query.isNotEmpty || filter.difficulty != null;
              return EmptyState(
                icon: filtering ? Icons.search_off : Icons.list_alt,
                title: filtering ? 'No matching plans' : 'No workout plans yet',
                message: filtering
                    ? 'Try a different search or difficulty.'
                    : 'Create a plan with your favourite exercises and reuse it every time you train.',
                action: filtering
                    ? null
                    : FilledButton.icon(
                        onPressed: () => context.push('/plans/new'),
                        icon: const Icon(Icons.add),
                        label: const Text('Create a plan')),
              );
            }
            return RefreshIndicator.adaptive(
              onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _PlanCard(plan: list[i]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.plan});
  final WorkoutPlan plan;

  @override
  Widget build(BuildContext context) {
    final cat = WorkoutCategory.fromApi(plan.category);
    final diff = Difficulty.fromApi(plan.difficulty);
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/plans/${plan.id}'),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(cat.icon, color: AppColors.primary),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                      child: Text(plan.name,
                          style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 6),
                  UnsyncedDot(synced: plan.synced),
                ]),
                const SizedBox(height: 4),
                Text('${cat.label} · ${formatMinutes(plan.durationMinutes)} · ${plural(plan.exercises.length, 'exercise')}',
                    style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: diff.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Text(diff.label, style: t.labelSmall?.copyWith(color: diff.color, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _HistoryTab extends ConsumerWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(sessionsProvider);
    final water = ref.watch(hydrationProvider).value ?? const [];
    final goal = ref.watch(profileProvider).value?.dailyWaterGoalMl ?? 2500;

    return sessions.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorState(message: '$e'),
      data: (list) {
        final now = ref.watch(todayProvider);
        final week = summarise('This week', startOfWeek(now), now, sessions: list, water: water, waterGoalMl: goal);
        final byDay = <DateTime, List<WorkoutSession>>{};
        for (final s in list) {
          byDay.putIfAbsent(dateOnly(s.performedAt.toLocal()), () => []).add(s);
        }

        return RefreshIndicator.adaptive(
          onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text('Weekly summary', style: Theme.of(context).textTheme.titleMedium),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                          child: StatTile(
                              icon: Icons.fitness_center, value: '${week.workouts}', label: 'Workouts', color: AppColors.primary)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: StatTile(
                              icon: Icons.timer_outlined, value: formatMinutes(week.minutes), label: 'Active', color: AppColors.water)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: StatTile(
                              icon: Icons.local_fire_department_outlined,
                              value: '${week.calories}',
                              label: 'kcal',
                              color: AppColors.energy)),
                    ]),
                    const SizedBox(height: 12),
                    ActivityBarChart(values: weekActivity(list, today: now), color: AppColors.primary, height: 140),
                  ]),
                ),
              ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyState(
                    icon: Icons.directions_run,
                    title: 'No workouts logged',
                    message: 'Tap "Log workout" after training to build your history.',
                  ),
                ),
              for (final entry in byDay.entries) ...[
                SectionHeader(formatDay(entry.key)),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(children: [for (final s in entry.value) _SessionTile(session: s)]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile({required this.session});
  final WorkoutSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cat = WorkoutCategory.fromApi(session.workoutType);
    final details = [
      formatMinutes(session.durationMinutes),
      if (session.calories != null) '${session.calories} kcal',
      formatTime(session.performedAt),
    ].join(' · ');

    return Dismissible(
      key: ValueKey(session.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) => confirmDelete(context, 'this workout'),
      onDismissed: (_) async {
        await ref.read(sessionRepositoryProvider).delete(session.id);
        if (context.mounted) showSnack(context, 'Workout deleted');
      },
      child: ListTile(
        onTap: () => context.push('/sessions/${session.id}/edit', extra: session),
        leading: CircleAvatar(
          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
          child: Icon(cat.icon, color: AppColors.primary, size: 20),
        ),
        title: Row(children: [
          Flexible(child: Text(session.planName ?? cat.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 6),
          UnsyncedDot(synced: session.synced),
        ]),
        subtitle: Text(session.notes == null ? details : '$details\n${session.notes}',
            maxLines: 2, overflow: TextOverflow.ellipsis),
        isThreeLine: session.notes != null,
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
