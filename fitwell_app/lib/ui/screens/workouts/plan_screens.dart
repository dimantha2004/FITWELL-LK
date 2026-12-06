import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums.dart';
import '../../../core/formatters.dart';
import '../../../core/theme.dart';
import '../../../core/validators.dart';
import '../../../data/local/database.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../widgets/common.dart';

class PlanDetailScreen extends ConsumerWidget {
  const PlanDetailScreen({super.key, required this.planId});
  final String planId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(planByIdProvider(planId));
    return plan.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorState(message: '$e')),
      data: (p) {
        if (p == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
                icon: Icons.search_off, title: 'Plan not found', message: 'It may have been deleted on another device.'),
          );
        }
        final cat = WorkoutCategory.fromApi(p.category);
        final diff = Difficulty.fromApi(p.difficulty);
        final t = Theme.of(context).textTheme;
        final totalSets = p.exercises.fold<int>(0, (a, e) => a + e.sets);

        return Scaffold(
          appBar: AppBar(
            title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Edit plan',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => context.push('/plans/${p.id}/edit', extra: p),
              ),
              IconButton(
                tooltip: 'Delete plan',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (!await confirmDelete(context, 'this plan')) return;
                  await ref.read(planRepositoryProvider).delete(p.id);
                  if (context.mounted) {
                    context.pop();
                    showSnack(context, 'Plan deleted');
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      Chip(avatar: Icon(cat.icon, size: 18), label: Text(cat.label)),
                      Chip(
                        avatar: CircleAvatar(backgroundColor: diff.color, radius: 5),
                        label: Text(diff.label),
                      ),
                      if (!p.synced) const Chip(avatar: Icon(Icons.cloud_upload_outlined, size: 18), label: Text('Not synced yet')),
                    ]),
                    if (p.description != null) ...[
                      const SizedBox(height: 12),
                      Text(p.description!, style: t.bodyMedium),
                    ],
                    const SizedBox(height: 16),
                    Row(children: [
                      Expanded(child: StatTile(icon: Icons.timer_outlined, value: formatMinutes(p.durationMinutes), label: 'Duration', color: AppColors.primary, vertical: true)),
                      const SizedBox(width: 8),
                      Expanded(child: StatTile(icon: Icons.format_list_numbered, value: '${p.exercises.length}', label: 'Exercises', color: AppColors.water, vertical: true)),
                      const SizedBox(width: 8),
                      Expanded(child: StatTile(icon: Icons.repeat, value: '$totalSets', label: 'Total sets', color: AppColors.energy, vertical: true)),
                    ]),
                  ]),
                ),
              ),
              const SectionHeader('Exercises'),
              if (p.exercises.isEmpty)
                const Card(child: ListTile(title: Text('No exercises in this plan')))
              else
                Card(
                  child: Column(children: [
                    for (final (i, e) in p.exercises.indexed)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                          child: Text('${i + 1}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                        ),
                        title: Text(e.name),
                        subtitle: Text('${plural(e.sets, 'set')} × ${plural(e.reps, 'rep')} · ${e.restSeconds}s rest'),
                      ),
                  ]),
                ),
              const SizedBox(height: 8),
              Text('Last updated ${formatDay(p.updatedAt)} at ${formatTime(p.updatedAt)}',
                  style: t.bodySmall, textAlign: TextAlign.center),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => context.push('/sessions/new?planId=${p.id}'),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Log this workout'),
          ),
        );
      },
    );
  }
}

/// Create or edit a workout plan with a dynamic list of exercises.
class PlanFormScreen extends ConsumerStatefulWidget {
  const PlanFormScreen({super.key, this.existing});
  final WorkoutPlan? existing;

  @override
  ConsumerState<PlanFormScreen> createState() => _PlanFormScreenState();
}

class _ExerciseRow {
  _ExerciseRow([Exercise? e])
      : name = TextEditingController(text: e?.name),
        sets = TextEditingController(text: '${e?.sets ?? 3}'),
        reps = TextEditingController(text: '${e?.reps ?? 10}'),
        rest = TextEditingController(text: '${e?.restSeconds ?? 60}');

  final TextEditingController name, sets, reps, rest;
  final key = UniqueKey();

  Exercise toExercise() => Exercise(
        name: name.text.trim(),
        sets: int.parse(sets.text.trim()),
        reps: int.parse(reps.text.trim()),
        restSeconds: int.parse(rest.text.trim()),
      );

  void dispose() {
    for (final c in [name, sets, reps, rest]) {
      c.dispose();
    }
  }
}

class _PlanFormScreenState extends ConsumerState<PlanFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _description = TextEditingController(text: widget.existing?.description);
  late final _duration = TextEditingController(text: '${widget.existing?.durationMinutes ?? 45}');
  late WorkoutCategory _category =
      widget.existing == null ? WorkoutCategory.strength : WorkoutCategory.fromApi(widget.existing!.category);
  late Difficulty _difficulty =
      widget.existing == null ? Difficulty.beginner : Difficulty.fromApi(widget.existing!.difficulty);
  late final List<_ExerciseRow> _rows =
      widget.existing?.exercises.map(_ExerciseRow.new).toList() ?? [_ExerciseRow()];
  bool _saving = false;

  bool get _editing => widget.existing != null;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _duration.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_rows.isEmpty) {
      showSnack(context, 'Add at least one exercise', error: true);
      return;
    }
    setState(() => _saving = true);
    await ref.read(planRepositoryProvider).upsert(
          existing: widget.existing,
          name: _name.text,
          description: _description.text,
          category: _category.api,
          difficulty: _difficulty.api,
          durationMinutes: int.parse(_duration.text.trim()),
          exercises: _rows.map((r) => r.toExercise()).toList(),
        );
    if (!mounted) return;
    context.pop();
    showSnack(context, _editing ? 'Plan updated' : 'Plan created');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_editing ? 'Edit plan' : 'New workout plan')),
      body: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 100,
              validator: (v) => Validators.required(v, 'Plan name', max: 100),
              decoration: const InputDecoration(labelText: 'Plan name', prefixIcon: Icon(Icons.title)),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _description,
              maxLength: 500,
              validator: (v) => Validators.maxLength(v, 'Description', 500),
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(labelText: 'Description (optional)', alignLabelWithHint: true),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<WorkoutCategory>(
              initialValue: _category,
              decoration: const InputDecoration(labelText: 'Category', prefixIcon: Icon(Icons.category_outlined)),
              items: [
                for (final c in WorkoutCategory.values)
                  DropdownMenuItem(value: c, child: Row(children: [Icon(c.icon, size: 20), const SizedBox(width: 10), Text(c.label)])),
              ],
              onChanged: (v) => setState(() => _category = v!),
            ),
            const SizedBox(height: 16),
            Text('Difficulty', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<Difficulty>(
              segments: [for (final d in Difficulty.values) ButtonSegment(value: d, label: Text(d.label))],
              selected: {_difficulty},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() => _difficulty = s.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _duration,
              keyboardType: TextInputType.number,
              validator: (v) => Validators.intRange(v, 5, 300, field: 'Duration'),
              decoration: const InputDecoration(
                  labelText: 'Estimated duration', suffixText: 'min', prefixIcon: Icon(Icons.timer_outlined)),
            ),
            const SizedBox(height: 8),
            SectionHeader('Exercises (${_rows.length})',
                action: 'Add', onAction: _rows.length >= 30 ? null : () => setState(() => _rows.add(_ExerciseRow()))),
            for (final (i, r) in _rows.indexed) _exerciseCard(i, r),
            OutlinedButton.icon(
              onPressed: _rows.length >= 30 ? null : () => setState(() => _rows.add(_ExerciseRow())),
              icon: const Icon(Icons.add),
              label: const Text('Add exercise'),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: Text(_editing ? 'Save changes' : 'Create plan'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _exerciseCard(int i, _ExerciseRow r) {
    InputDecoration small(String label, [String? suffix]) =>
        InputDecoration(labelText: label, suffixText: suffix, isDense: true);
    return Card(
      key: r.key,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 12),
        child: Column(children: [
          Row(children: [
            Text('Exercise ${i + 1}', style: Theme.of(context).textTheme.labelLarge),
            const Spacer(),
            IconButton(
              tooltip: 'Remove exercise',
              icon: const Icon(Icons.remove_circle_outline, color: AppColors.danger),
              onPressed: () => setState(() => _rows.removeAt(i).dispose()),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(children: [
              TextFormField(
                controller: r.name,
                textCapitalization: TextCapitalization.words,
                maxLength: 100,
                validator: (v) => Validators.required(v, 'Exercise name', max: 100),
                decoration: small('Name (e.g. Squats)').copyWith(counterText: ''),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                    child: TextFormField(
                        controller: r.sets,
                        keyboardType: TextInputType.number,
                        validator: (v) => Validators.intRange(v, 1, 20, field: 'Sets'),
                        decoration: small('Sets'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextFormField(
                        controller: r.reps,
                        keyboardType: TextInputType.number,
                        validator: (v) => Validators.intRange(v, 1, 200, field: 'Reps'),
                        decoration: small('Reps'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextFormField(
                        controller: r.rest,
                        keyboardType: TextInputType.number,
                        validator: (v) => Validators.intRange(v, 0, 600, field: 'Rest'),
                        decoration: small('Rest', 's'))),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
