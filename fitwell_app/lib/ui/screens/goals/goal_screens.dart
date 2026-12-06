import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums.dart';
import '../../../core/formatters.dart';
import '../../../core/theme.dart';
import '../../../core/validators.dart';
import '../../../data/local/database.dart';
import '../../../domain/stats.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../../state/sync_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/sync_status.dart';
import '../../widgets/weekly_activity_chart.dart';

enum _Period { week, month }

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  _Period _period = _Period.week;

  @override
  Widget build(BuildContext context) {
    final goalsAsync = ref.watch(goalsProvider);
    final progress = ref.watch(goalProgressProvider);
    final sessions = ref.watch(sessionsProvider).value ?? const [];
    final water = ref.watch(hydrationProvider).value ?? const [];
    final waterGoal = ref.watch(profileProvider).value?.dailyWaterGoalMl ?? 2500;

    final now = ref.watch(todayProvider);
    final summary = _period == _Period.week
        ? summarise('This week', startOfWeek(now), now, sessions: sessions, water: water, waterGoalMl: waterGoal)
        : summarise('This month', DateTime(now.year, now.month, 1), now,
            sessions: sessions, water: water, waterGoalMl: waterGoal);
    final chart = _period == _Period.week ? weeklyMinutes(sessions, count: 6, today: now) : monthlyMinutes(sessions, count: 6, today: now);

    final active = progress.where((p) => p.status == GoalStatus.active).toList();
    final completed = progress.where((p) => p.status == GoalStatus.completed).toList();
    final ended = progress.where((p) => p.status == GoalStatus.overdue).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Goals & progress'), actions: const [SyncStatusBadge(), SizedBox(width: 12)]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'goals-fab',
        backgroundColor: AppColors.goals,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/goals/new'),
        icon: const Icon(Icons.flag),
        label: const Text('New goal'),
      ),
      body: goalsAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator.adaptive(
              onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  SegmentedButton<_Period>(
                    segments: const [
                      ButtonSegment(value: _Period.week, label: Text('Weekly')),
                      ButtonSegment(value: _Period.month, label: Text('Monthly')),
                    ],
                    selected: {_period},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => _period = s.first),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(summary.label, style: Theme.of(context).textTheme.titleMedium),
                        ),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(child: StatTile(icon: Icons.fitness_center, value: '${summary.workouts}', label: 'Workouts', color: AppColors.primary)),
                          const SizedBox(width: 8),
                          Expanded(child: StatTile(icon: Icons.timer_outlined, value: formatMinutes(summary.minutes), label: 'Active', color: AppColors.energy)),
                        ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          Expanded(
                              child: StatTile(
                                  icon: Icons.water_drop_outlined,
                                  value: '${summary.waterGoalDays}/${summary.days}',
                                  label: 'Water goal days',
                                  color: AppColors.water)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: StatTile(
                                  icon: Icons.emoji_events_outlined,
                                  value: '${completed.length}/${progress.length}',
                                  label: 'Goals completed',
                                  color: AppColors.goals)),
                        ]),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 6),
                          child: Text(
                              _period == _Period.week ? 'Active minutes - last 6 weeks' : 'Active minutes - last 6 months',
                              style: Theme.of(context).textTheme.labelMedium),
                        ),
                        ActivityBarChart(
                          values: chart,
                          color: AppColors.goals,
                          labelFormat: _period == _Period.week ? 'd/M' : 'MMM',
                          highlightLast: true,
                          height: 150,
                        ),
                      ]),
                    ),
                  ),
                  if (progress.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: EmptyState(
                        icon: Icons.flag_outlined,
                        title: 'No goals yet',
                        message: 'Goals like "12 workouts this month" track themselves from what you log.',
                        action: FilledButton.icon(
                          onPressed: () => context.push('/goals/new'),
                          icon: const Icon(Icons.add),
                          label: const Text('Create a goal'),
                        ),
                      ),
                    ),
                  ..._section('Active', active),
                  ..._section('Completed', completed),
                  ..._section('Ended', ended),
                ],
              ),
            ),
    );
  }

  List<Widget> _section(String title, List<GoalProgress> items) => items.isEmpty
      ? const []
      : [
          SectionHeader('$title (${items.length})'),
          for (final p in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GoalProgressCard(
                progress: p,
                onTap: () => context.push('/goals/${p.goal.id}/edit', extra: p.goal),
                trailing: _GoalMenu(progress: p),
              ),
            ),
        ];
}

class _GoalMenu extends ConsumerWidget {
  const _GoalMenu({required this.progress});
  final GoalProgress progress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goal = progress.goal;
    return PopupMenuButton<String>(
      tooltip: 'Goal actions',
      onSelected: (v) async {
        switch (v) {
          case 'progress':
            await _updateProgress(context, ref, goal);
          case 'edit':
            context.push('/goals/${goal.id}/edit', extra: goal);
          case 'delete':
            if (await confirmDelete(context, 'this goal')) {
              await ref.read(goalRepositoryProvider).delete(goal.id);
              if (context.mounted) showSnack(context, 'Goal deleted');
            }
        }
      },
      itemBuilder: (_) => [
        if (progress.type == GoalType.custom)
          const PopupMenuItem(value: 'progress', child: ListTile(leading: Icon(Icons.trending_up), title: Text('Update progress'))),
        const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
        const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'))),
      ],
    );
  }

  Future<void> _updateProgress(BuildContext context, WidgetRef ref, FitnessGoal goal) async {
    var text = formatNumber(goal.currentValue);
    final key = GlobalKey<FormState>();
    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update progress'),
        content: Form(
          key: key,
          child: TextFormField(
            initialValue: text,
            onChanged: (v) => text = v,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (v) => Validators.doubleRange(v, 0, 100000, field: 'Progress'),
            decoration: InputDecoration(labelText: 'Current value', suffixText: goal.unit),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(ctx, double.parse(text.trim()));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (value == null) return;
    await ref.read(goalRepositoryProvider).setProgress(goal, value);
    if (context.mounted) {
      showSnack(context, value >= goal.targetValue ? 'Goal completed - congratulations! 🏆' : 'Progress updated');
    }
  }
}

class GoalFormScreen extends ConsumerStatefulWidget {
  const GoalFormScreen({super.key, this.existing});
  final FitnessGoal? existing;

  @override
  ConsumerState<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends ConsumerState<GoalFormScreen> {
  final _form = GlobalKey<FormState>();
  late GoalType _type = widget.existing == null ? GoalType.sessions : GoalType.fromApi(widget.existing!.goalType);
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _target = TextEditingController(text: widget.existing == null ? '12' : formatNumber(widget.existing!.targetValue));
  late final _current = TextEditingController(text: widget.existing == null ? '0' : formatNumber(widget.existing!.currentValue));
  late final _unit = TextEditingController(text: widget.existing?.unit ?? _type.defaultUnit);
  late DateTime _start = widget.existing?.startDate ?? dateOnly(DateTime.now());
  late DateTime _end = widget.existing?.targetDate ?? dateOnly(DateTime.now()).add(const Duration(days: 30));
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_title, _target, _current, _unit]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _hint => switch (_type) {
        GoalType.sessions => 'Counts workouts you log between the start and target dates.',
        GoalType.activeMinutes => 'Adds up the minutes of every workout in the date range.',
        GoalType.hydrationDays => 'Counts days in the range where you reached your daily water goal.',
        GoalType.weight => 'Compares your latest journal weight with your weight at the start date.',
        GoalType.custom => 'Track anything (e.g. km run, push-ups). You update progress yourself.',
      };

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_end.isBefore(_start)) {
      showSnack(context, 'Target date must be on or after the start date', error: true);
      return;
    }
    setState(() => _saving = true);
    await ref.read(goalRepositoryProvider).upsert(
          existing: widget.existing,
          title: _title.text,
          goalType: _type.api,
          targetValue: double.parse(_target.text.trim()),
          currentValue: _type == GoalType.custom ? double.parse(_current.text.trim()) : 0,
          unit: _type == GoalType.custom ? _unit.text : _type.defaultUnit,
          startDate: _start,
          targetDate: _end,
        );
    if (!mounted) return;
    context.pop();
    showSnack(context, widget.existing == null ? 'Goal created' : 'Goal updated');
  }

  Future<DateTime?> _pick(DateTime initial) =>
      showDatePicker(context: context, initialDate: initial, firstDate: DateTime(2020), lastDate: DateTime(2035));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New goal' : 'Edit goal'),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Delete goal',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDelete(context, 'this goal')) return;
                await ref.read(goalRepositoryProvider).delete(widget.existing!.id);
                if (context.mounted) context.pop();
              },
            ),
        ],
      ),
      body: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _title,
              maxLength: 100,
              textCapitalization: TextCapitalization.sentences,
              validator: (v) => Validators.required(v, 'Title', max: 100),
              decoration: const InputDecoration(
                  labelText: 'Goal title', hintText: 'e.g. Work out 12 times this month', prefixIcon: Icon(Icons.flag_outlined)),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<GoalType>(
              initialValue: _type,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'How is progress measured?'),
              items: [
                for (final g in GoalType.values)
                  DropdownMenuItem(value: g, child: Row(children: [Icon(g.icon, size: 20), const SizedBox(width: 10), Flexible(child: Text(g.label))])),
              ],
              onChanged: (v) => setState(() {
                _type = v!;
                _unit.text = v.defaultUnit;
              }),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
              child: Text(_hint, style: Theme.of(context).textTheme.bodySmall),
            ),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _target,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) => Validators.doubleRange(v, _type == GoalType.weight ? 20 : 1, _type == GoalType.weight ? 400 : 100000,
                      field: 'Target'),
                  decoration: InputDecoration(labelText: _type == GoalType.weight ? 'Target weight' : 'Target'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _unit,
                  enabled: _type == GoalType.custom,
                  maxLength: 20,
                  validator: (v) => Validators.required(v, 'Unit', max: 20),
                  decoration: const InputDecoration(labelText: 'Unit', counterText: ''),
                ),
              ),
            ]),
            if (_type == GoalType.custom) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _current,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) => Validators.doubleRange(v, 0, 100000, field: 'Progress'),
                decoration: const InputDecoration(labelText: 'Progress so far'),
              ),
            ],
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.play_arrow_outlined),
                  label: Text('Start: ${formatShortDate(_start)}'),
                  onPressed: () async {
                    final d = await _pick(_start);
                    if (d != null) setState(() => _start = d);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.flag),
                  label: Text('Target: ${formatShortDate(_end)}'),
                  onPressed: () async {
                    final d = await _pick(_end);
                    if (d != null) setState(() => _end = d);
                  },
                ),
              ),
            ]),
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.goals),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(widget.existing == null ? 'Create goal' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
