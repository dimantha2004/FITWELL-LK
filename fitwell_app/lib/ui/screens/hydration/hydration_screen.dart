import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../widgets/water_bottle.dart';
import '../../widgets/weekly_activity_chart.dart';

class HydrationScreen extends ConsumerWidget {
  const HydrationScreen({super.key});

  Future<void> _quickAdd(BuildContext context, WidgetRef ref, int ml) async {
    await ref.read(hydrationRepositoryProvider).upsert(amountMl: ml, drinkType: DrinkType.water.api, loggedAt: DateTime.now());
    if (context.mounted) showSnack(context, 'Added ${formatMl(ml)}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayHydrationProvider);
    final all = ref.watch(hydrationProvider);
    final t = Theme.of(context).textTheme;
    final remaining = (today.goalMl - today.totalMl).clamp(0, 1 << 31);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hydration'),
        actions: [
          const SyncStatusBadge(),
          IconButton(
            tooltip: 'Daily goal',
            icon: const Icon(Icons.tune),
            onPressed: () => showDialog(context: context, builder: (_) => const _GoalDialog()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'water-fab',
        backgroundColor: AppColors.water,
        onPressed: () => showHydrationSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('Custom'),
      ),
      body: all.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (records) {
          final history = waterHistory(records, days: 14, today: ref.watch(todayProvider));
          return RefreshIndicator.adaptive(
            onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(children: [
                      WaterBottle(fraction: today.fraction, width: 104, height: 170),
                      const SizedBox(width: 22),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Today', style: t.labelLarge?.copyWith(color: AppColors.water)),
                          Text(formatMl(today.totalMl), style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
                          Text('of ${formatMl(today.goalMl)} goal', style: t.bodyMedium),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                                value: today.fraction, minHeight: 8, color: AppColors.water,
                                backgroundColor: AppColors.water.withValues(alpha: 0.15)),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            remaining == 0 ? 'Goal reached - great job! 🎉' : '${formatMl(remaining)} to go',
                            style: t.bodySmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                ),
                const SectionHeader('Quick add'),
                Row(children: [
                  for (final ml in const [150, 250, 500, 750])
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            foregroundColor: AppColors.water,
                            side: BorderSide(color: AppColors.water.withValues(alpha: 0.5)),
                          ),
                          onPressed: () => _quickAdd(context, ref, ml),
                          child: Column(children: [
                            Icon(Icons.water_drop, size: ml >= 500 ? 24 : 18),
                            Text('$ml ml'),
                          ]),
                        ),
                      ),
                    ),
                ]),
                SectionHeader("Today's drinks (${today.entries.length})"),
                if (today.entries.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.local_drink_outlined),
                      title: Text('Nothing logged today'),
                      subtitle: Text('Use quick add after each glass of water'),
                    ),
                  )
                else
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [for (final r in today.entries) _EntryTile(record: r)]),
                  ),
                const SectionHeader('Last 14 days'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                    child: ActivityBarChart(
                      values: history,
                      color: AppColors.water,
                      unit: 'ml',
                      labelFormat: 'd',
                      goalLine: today.goalMl.toDouble(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  child: Column(children: [
                    for (final d in history.reversed.skip(1).take(7))
                      ListTile(
                        dense: true,
                        leading: Icon(
                          d.value >= today.goalMl ? Icons.check_circle : Icons.radio_button_unchecked,
                          color: d.value >= today.goalMl ? AppColors.success : Theme.of(context).colorScheme.outline,
                        ),
                        title: Text(formatDay(d.day)),
                        trailing: Text(formatMl(d.value.toInt()), style: t.titleSmall),
                        onTap: () => _showDay(context, d.day),
                      ),
                  ]),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showDay(BuildContext context, DateTime day) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      // Watches the records, so an edit or delete made from this sheet shows up in it.
      builder: (_) => Consumer(builder: (context, ref, _) {
        final all = ref.watch(hydrationProvider).value ?? const <HydrationRecord>[];
        final entries = all.where((r) => dateOnly(r.loggedAt.toLocal()) == day).toList();
        return SafeArea(
          child: entries.isEmpty
              ? const Padding(padding: EdgeInsets.all(32), child: Text('No drinks logged on this day'))
              : ListView(shrinkWrap: true, children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(formatDay(day), style: Theme.of(context).textTheme.titleMedium),
                  ),
                  for (final r in entries) _EntryTile(record: r),
                ]),
        );
      }),
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const _EntryTile({required this.record});
  final HydrationRecord record;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = DrinkType.fromApi(record.drinkType);
    return Dismissible(
      key: ValueKey(record.id),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppColors.danger,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) => confirmDelete(context, 'this drink'),
      onDismissed: (_) => ref.read(hydrationRepositoryProvider).delete(record.id),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.water.withValues(alpha: 0.12),
          child: Icon(type.icon, color: AppColors.water, size: 20),
        ),
        title: Row(children: [
          Text('${formatMl(record.amountMl)} ${type.label.toLowerCase()}'),
          const SizedBox(width: 6),
          UnsyncedDot(synced: record.synced),
        ]),
        subtitle: Text(formatTime(record.loggedAt)),
        trailing: IconButton(
          tooltip: 'Edit',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => showHydrationSheet(context, existing: record),
        ),
      ),
    );
  }
}

/// Bottom sheet to add a custom drink or edit/delete an existing one.
Future<void> showHydrationSheet(BuildContext context, {HydrationRecord? existing}) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HydrationSheet(existing: existing),
    );

class _HydrationSheet extends ConsumerStatefulWidget {
  const _HydrationSheet({this.existing});
  final HydrationRecord? existing;

  @override
  ConsumerState<_HydrationSheet> createState() => _HydrationSheetState();
}

class _HydrationSheetState extends ConsumerState<_HydrationSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(text: '${widget.existing?.amountMl ?? 300}');
  late DrinkType _type = widget.existing == null ? DrinkType.water : DrinkType.fromApi(widget.existing!.drinkType);
  bool _saving = false;
  bool _timeError = false;
  late DateTime _time = widget.existing?.loggedAt.toLocal() ?? DateTime.now();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    setState(() => _timeError = _time.isAfter(DateTime.now()));
    if (!valid || _timeError) return;
    setState(() => _saving = true);
    await ref.read(hydrationRepositoryProvider).upsert(
        existing: widget.existing, amountMl: int.parse(_amount.text.trim()), drinkType: _type.api, loggedAt: _time);
    if (!mounted) return;
    Navigator.pop(context);
    showSnack(context, widget.existing == null ? 'Drink added' : 'Drink updated');
  }

  @override
  Widget build(BuildContext context) {
    // Scrolls, because the form is taller than a small screen with the keyboard open.
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.existing == null ? 'Add a drink' : 'Edit drink', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in DrinkType.values)
              ChoiceChip(
                avatar: Icon(d.icon, size: 18),
                label: Text(d.label),
                selected: _type == d,
                onSelected: (_) => setState(() => _type = d),
              ),
          ]),
          const SizedBox(height: 16),
          TextFormField(
            controller: _amount,
            keyboardType: TextInputType.number,
            validator: (v) => Validators.intRange(v, 50, 3000, field: 'Amount'),
            decoration: const InputDecoration(labelText: 'Amount', suffixText: 'ml', prefixIcon: Icon(Icons.water_drop_outlined)),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text('${formatDay(_time)} at ${formatTime(_time)}'),
            onPressed: () async {
              final tm = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_time));
              if (tm == null || !mounted) return;
              setState(() {
                _time = DateTime(_time.year, _time.month, _time.day, tm.hour, tm.minute);
                _timeError = _time.isAfter(DateTime.now());
              });
            },
          ),
          // Inline, because a SnackBar would be hidden behind this bottom sheet.
          if (_timeError)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text('A drink cannot be logged in the future',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.danger)),
            ),
          const SizedBox(height: 20),
          Row(children: [
            if (widget.existing != null) ...[
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Delete'),
                  onPressed: () async {
                    if (!await confirmDelete(context, 'this drink')) return;
                    await ref.read(hydrationRepositoryProvider).delete(widget.existing!.id);
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.water),
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check),
                label: const Text('Save'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Configure the daily hydration goal (saved locally first, then synced to the profile).
class _GoalDialog extends ConsumerStatefulWidget {
  const _GoalDialog();

  @override
  ConsumerState<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends ConsumerState<_GoalDialog> {
  late double _goal = ref.read(profileRepositoryProvider).current.dailyWaterGoalMl.toDouble();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daily water goal'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(formatMl(_goal.round()), style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: AppColors.water)),
        Slider(
          value: _goal,
          min: 500,
          max: 8000,
          divisions: 30,
          activeColor: AppColors.water,
          label: formatMl(_goal.round()),
          onChanged: (v) => setState(() => _goal = v),
        ),
        Text('The Sri Lankan dietary guidelines (Ministry of Health, 2021) advise 1.5 to 2 litres of water a day. '
            'Needs vary with activity and climate.',
            style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
          onPressed: () async {
            final profile = ref.read(profileRepositoryProvider);
            await profile.update(fullName: profile.current.fullName, dailyWaterGoalMl: _goal.round());
            if (context.mounted) {
              Navigator.pop(context);
              showSnack(context, 'Daily goal set to ${formatMl(_goal.round())}');
            }
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
