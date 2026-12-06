import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/enums.dart';
import '../../../core/formatters.dart';
import '../../../core/validators.dart';
import '../../../data/local/database.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../widgets/common.dart';

/// Log a completed workout (or edit one). Picking a plan pre-fills type and duration.
class SessionFormScreen extends ConsumerStatefulWidget {
  const SessionFormScreen({super.key, this.existing, this.planId});
  final WorkoutSession? existing;
  final String? planId;

  @override
  ConsumerState<SessionFormScreen> createState() => _SessionFormScreenState();
}

class _SessionFormScreenState extends ConsumerState<SessionFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _duration = TextEditingController(text: widget.existing?.durationMinutes.toString() ?? '30');
  late final _calories = TextEditingController(text: widget.existing?.calories?.toString() ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late WorkoutCategory _type =
      widget.existing == null ? WorkoutCategory.strength : WorkoutCategory.fromApi(widget.existing!.workoutType);
  late DateTime _when = widget.existing?.performedAt.toLocal() ?? DateTime.now();
  late String? _planId = widget.existing?.planId ?? widget.planId;
  bool _prefilled = false;
  bool _saving = false;

  @override
  void dispose() {
    _duration.dispose();
    _calories.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _applyPlan(WorkoutPlan? p) {
    setState(() {
      _planId = p?.id;
      if (p != null) {
        _type = WorkoutCategory.fromApi(p.category);
        _duration.text = '${p.durationMinutes}';
      }
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (d != null) setState(() => _when = DateTime(d.year, d.month, d.day, _when.hour, _when.minute));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (t != null) setState(() => _when = DateTime(_when.year, _when.month, _when.day, t.hour, t.minute));
  }

  Future<void> _save(List<WorkoutPlan> plans) async {
    if (!_form.currentState!.validate()) return;
    if (_when.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      showSnack(context, 'A completed workout cannot be in the future', error: true);
      return;
    }
    setState(() => _saving = true);
    final plan = plans.where((p) => p.id == _planId).firstOrNull;
    await ref.read(sessionRepositoryProvider).upsert(
          existing: widget.existing,
          plan: plan,
          workoutType: _type.api,
          durationMinutes: int.parse(_duration.text.trim()),
          calories: _calories.text.trim().isEmpty ? null : int.parse(_calories.text.trim()),
          performedAt: _when,
          notes: _notes.text,
        );
    if (!mounted) return;
    context.pop();
    showSnack(context, widget.existing == null ? 'Workout logged - nice work!' : 'Workout updated');
  }

  Future<void> _delete() async {
    if (!await confirmDelete(context, 'this workout')) return;
    await ref.read(sessionRepositoryProvider).delete(widget.existing!.id);
    if (!mounted) return;
    context.pop();
    showSnack(context, 'Workout deleted');
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(allPlansProvider).value ?? const <WorkoutPlan>[];
    // Pre-fill from the plan passed in the route once the plans have loaded.
    if (!_prefilled && widget.existing == null && widget.planId != null) {
      final p = plans.where((p) => p.id == widget.planId).firstOrNull;
      if (p != null) {
        _prefilled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _applyPlan(p));
      }
    }
    final planStillExists = _planId == null || plans.any((p) => p.id == _planId);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Log workout' : 'Edit workout'),
        actions: [
          if (widget.existing != null)
            IconButton(tooltip: 'Delete workout', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            DropdownButtonFormField<String?>(
              key: ValueKey('plan-$_planId-${plans.length}'),
              isExpanded: true,
              initialValue: planStillExists ? _planId : null,
              decoration: const InputDecoration(labelText: 'Workout plan (optional)', prefixIcon: Icon(Icons.list_alt)),
              items: [
                const DropdownMenuItem(value: null, child: Text('No plan - free workout')),
                for (final p in plans) DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (id) => _applyPlan(plans.where((p) => p.id == id).firstOrNull),
            ),
            const SizedBox(height: 16),
            Text('Workout type', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in WorkoutCategory.values)
                ChoiceChip(
                  avatar: Icon(c.icon, size: 18),
                  label: Text(c.label),
                  selected: _type == c,
                  onSelected: (_) => setState(() => _type = c),
                ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  validator: (v) => Validators.intRange(v, 1, 600, field: 'Duration'),
                  decoration: const InputDecoration(labelText: 'Duration', suffixText: 'min', prefixIcon: Icon(Icons.timer_outlined)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _calories,
                  keyboardType: TextInputType.number,
                  validator: (v) => Validators.intRange(v, 0, 5000, field: 'Calories', optional: true),
                  decoration: const InputDecoration(
                      labelText: 'Calories', suffixText: 'kcal', prefixIcon: Icon(Icons.local_fire_department_outlined)),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.event),
                  label: Text(formatDay(_when)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.schedule),
                  label: Text(formatTime(_when)),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              maxLength: 500,
              validator: (v) => Validators.maxLength(v, 'Notes', 500),
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                  labelText: 'Notes (optional)', hintText: 'How did it feel?', alignLabelWithHint: true),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : () => _save(plans),
              icon: const Icon(Icons.check),
              label: Text(widget.existing == null ? 'Save workout' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}
