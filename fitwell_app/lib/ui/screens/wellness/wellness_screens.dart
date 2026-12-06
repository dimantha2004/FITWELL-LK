import 'package:fl_chart/fl_chart.dart';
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
import '../../../state/sync_controller.dart';
import '../../widgets/common.dart';
import '../../widgets/sync_status.dart';

enum _Metric { weight, sleep, mood }

class WellnessScreen extends ConsumerStatefulWidget {
  const WellnessScreen({super.key});

  @override
  ConsumerState<WellnessScreen> createState() => _WellnessScreenState();
}

class _WellnessScreenState extends ConsumerState<WellnessScreen> {
  _Metric _metric = _Metric.weight;

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(wellnessProvider);
    final today = ref.watch(todayProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Wellness journal'), actions: const [SyncStatusBadge(), SizedBox(width: 12)]),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'journal-fab',
        backgroundColor: AppColors.wellness,
        foregroundColor: Colors.white,
        onPressed: () => context.push('/journal/new'),
        icon: const Icon(Icons.edit_note),
        label: const Text('New entry'),
      ),
      body: entries.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: '$e'),
        data: (list) => RefreshIndicator.adaptive(
          onRefresh: () => ref.read(syncControllerProvider.notifier).sync(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              const _Disclaimer(),
              const SizedBox(height: 12),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyState(
                    icon: Icons.self_improvement,
                    title: 'Start your journal',
                    message: 'Record your weight, sleep and mood to see how they change over time.',
                  ),
                )
              else ...[
                _Summary(list: list, today: today),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 14, 16, 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SegmentedButton<_Metric>(
                        segments: const [
                          ButtonSegment(value: _Metric.weight, label: Text('Weight'), icon: Icon(Icons.monitor_weight_outlined)),
                          ButtonSegment(value: _Metric.sleep, label: Text('Sleep'), icon: Icon(Icons.bedtime_outlined)),
                          ButtonSegment(value: _Metric.mood, label: Text('Mood'), icon: Icon(Icons.mood)),
                        ],
                        selected: {_metric},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) => setState(() => _metric = s.first),
                      ),
                      const SizedBox(height: 16),
                      _TrendChart(entries: list, metric: _metric),
                    ]),
                  ),
                ),
                const SectionHeader('Entries'),
                for (final w in list)
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: _EntryCard(entry: w)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: AppColors.wellness.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.info_outline, color: AppColors.wellness, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This journal is for personal tracking only. It does not give medical advice or diagnoses - '
              'talk to a health professional about any health concerns.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ]),
      );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.list, required this.today});
  final List<WellnessRecord> list; // newest first
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final weights = list.where((w) => w.weightKg != null).toList();
    final weekAgo = today.subtract(const Duration(days: 6));
    final lastWeek = list.where((w) => !dateOnly(w.entryDate).isBefore(weekAgo)).toList();
    final sleeps = lastWeek.where((w) => w.sleepHours != null).map((w) => w.sleepHours!).toList();
    final avgSleep = sleeps.isEmpty ? null : sleeps.reduce((a, b) => a + b) / sleeps.length;
    final avgMood = lastWeek.isEmpty ? null : lastWeek.map((w) => w.mood).reduce((a, b) => a + b) / lastWeek.length;
    final change = weights.length < 2 ? null : weights.first.weightKg! - weights.last.weightKg!;

    return Row(children: [
      Expanded(
        child: StatTile(
          icon: Icons.monitor_weight_outlined,
          value: weights.isEmpty ? '–' : '${formatNumber(weights.first.weightKg!)} kg',
          label: change == null ? 'Latest weight' : '${change >= 0 ? '+' : ''}${formatNumber(change)} kg overall',
          color: AppColors.wellness,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: StatTile(
          icon: Icons.bedtime_outlined,
          value: avgSleep == null ? '–' : '${formatNumber(avgSleep)} h',
          label: 'Avg sleep (7d)',
          color: AppColors.water,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: StatTile(
          icon: Icons.mood,
          value: avgMood == null ? '–' : moodEmojis[avgMood.round() - 1],
          label: 'Avg mood (7d)',
          color: AppColors.goals,
        ),
      ),
    ]);
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.entries, required this.metric});
  final List<WellnessRecord> entries;
  final _Metric metric;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    double? valueOf(WellnessRecord w) => switch (metric) {
          _Metric.weight => w.weightKg,
          _Metric.sleep => w.sleepHours,
          _Metric.mood => w.mood.toDouble(),
        };
    // Oldest first, last 30 entries that have this metric.
    final points = entries.reversed.where((w) => valueOf(w) != null).toList();
    final shown = points.length > 30 ? points.sublist(points.length - 30) : points;
    final color = switch (metric) {
      _Metric.weight => AppColors.wellness,
      _Metric.sleep => AppColors.water,
      _Metric.mood => AppColors.goals,
    };

    if (shown.length < 2) {
      return SizedBox(
        height: 160,
        child: Center(
          child: Text('Add at least two entries with this value to see a trend.',
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        ),
      );
    }

    final values = shown.map((w) => valueOf(w)!).toList();
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final pad = metric == _Metric.mood ? 0.5 : ((maxV - minV) * 0.2).clamp(0.5, double.infinity);

    return SizedBox(
      height: 180,
      child: LineChart(LineChartData(
        minY: metric == _Metric.mood ? 0.5 : minV - pad,
        maxY: metric == _Metric.mood ? 5.5 : maxV + pad,
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: scheme.outlineVariant.withValues(alpha: 0.4), strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              minIncluded: false,
              maxIncluded: false,
              interval: metric == _Metric.mood ? 1 : null,
              getTitlesWidget: (v, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  metric == _Metric.mood
                      ? (v >= 1 && v <= 5 && v == v.roundToDouble() ? moodEmojis[v.toInt() - 1] : '')
                      : formatNumber(v),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              maxIncluded: false,
              interval: (shown.length / 4).ceilToDouble().clamp(1, double.infinity),
              getTitlesWidget: (v, meta) {
                final i = v.toInt();
                if (i < 0 || i >= shown.length || v != v.roundToDouble()) return const SizedBox.shrink();
                return SideTitleWidget(
                    meta: meta, child: Text(formatShortDate(shown[i].entryDate), style: Theme.of(context).textTheme.labelSmall));
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => scheme.inverseSurface,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${formatNumber(s.y)}${metric == _Metric.weight ? ' kg' : metric == _Metric.sleep ? ' h' : ''}\n${formatShortDate(shown[s.x.toInt()].entryDate)}',
                  TextStyle(color: scheme.onInverseSurface, fontSize: 12),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i])],
            isCurved: true,
            preventCurveOverShooting: true,
            color: color,
            barWidth: 3,
            dotData: FlDotData(show: shown.length <= 15),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0.0)],
              ),
            ),
          ),
        ],
      )),
    );
  }
}

class _EntryCard extends ConsumerWidget {
  const _EntryCard({required this.entry});
  final WellnessRecord entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Dismissible(
      key: ValueKey(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        decoration: BoxDecoration(color: AppColors.danger, borderRadius: BorderRadius.circular(16)),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Icon(Icons.delete_outline, color: Colors.white),
      ),
      confirmDismiss: (_) => confirmDelete(context, 'this journal entry'),
      onDismissed: (_) => ref.read(wellnessRepositoryProvider).delete(entry.id),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/journal/${entry.id}/edit', extra: entry),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(moodEmojis[entry.mood - 1], style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(formatDay(entry.entryDate), style: t.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(width: 6),
                    UnsyncedDot(synced: entry.synced),
                  ]),
                  const SizedBox(height: 4),
                  Wrap(spacing: 12, children: [
                    Text('${moodLabels[entry.mood - 1]} mood', style: t.bodySmall),
                    if (entry.sleepHours != null) Text('😴 ${formatNumber(entry.sleepHours!)} h', style: t.bodySmall),
                    if (entry.weightKg != null) Text('⚖️ ${formatNumber(entry.weightKg!)} kg', style: t.bodySmall),
                  ]),
                  if (entry.notes != null) ...[
                    const SizedBox(height: 6),
                    Text(entry.notes!, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodyMedium),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class WellnessFormScreen extends ConsumerStatefulWidget {
  const WellnessFormScreen({super.key, this.existing});
  final WellnessRecord? existing;

  @override
  ConsumerState<WellnessFormScreen> createState() => _WellnessFormScreenState();
}

class _WellnessFormScreenState extends ConsumerState<WellnessFormScreen> {
  final _form = GlobalKey<FormState>();
  late final _weight = TextEditingController(text: widget.existing?.weightKg?.toString() ?? '');
  late final _sleep = TextEditingController(text: widget.existing?.sleepHours?.toString() ?? '');
  late final _notes = TextEditingController(text: widget.existing?.notes);
  late DateTime _date = widget.existing?.entryDate ?? dateOnly(DateTime.now());
  late int? _mood = widget.existing?.mood;
  bool _moodError = false;
  bool _saving = false;

  @override
  void dispose() {
    _weight.dispose();
    _sleep.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final valid = _form.currentState!.validate();
    setState(() => _moodError = _mood == null);
    if (!valid || _mood == null) return;
    setState(() => _saving = true);
    double? parse(TextEditingController c) => c.text.trim().isEmpty ? null : double.parse(c.text.trim());
    await ref.read(wellnessRepositoryProvider).upsert(
          existing: widget.existing,
          entryDate: _date,
          weightKg: parse(_weight),
          sleepHours: parse(_sleep),
          mood: _mood!,
          notes: _notes.text,
        );
    if (!mounted) return;
    context.pop();
    showSnack(context, widget.existing == null ? 'Journal entry saved' : 'Entry updated');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New journal entry' : 'Edit entry'),
        actions: [
          if (widget.existing != null)
            IconButton(
              tooltip: 'Delete entry',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await confirmDelete(context, 'this journal entry')) return;
                await ref.read(wellnessRepositoryProvider).delete(widget.existing!.id);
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
            OutlinedButton.icon(
              icon: const Icon(Icons.event),
              label: Text(formatDay(_date)),
              onPressed: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (d != null) setState(() => _date = d);
              },
            ),
            const SizedBox(height: 20),
            Text('How are you feeling?', style: t.titleSmall),
            const SizedBox(height: 10),
            MoodSelector(value: _mood, onChanged: (m) => setState(() {
                  _mood = m;
                  _moodError = false;
                })),
            // Always in the list: inserting a child would recreate the fields below and lose their error text.
            Visibility(
              visible: _moodError,
              child: Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text('Please choose your mood', style: t.bodySmall?.copyWith(color: AppColors.danger)),
              ),
            ),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _weight,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) => Validators.doubleRange(v, 20, 400, field: 'Weight', optional: true),
                  decoration: const InputDecoration(
                      labelText: 'Weight', suffixText: 'kg', prefixIcon: Icon(Icons.monitor_weight_outlined)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _sleep,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: (v) => Validators.doubleRange(v, 0, 24, field: 'Sleep', optional: true),
                  decoration: const InputDecoration(labelText: 'Sleep', suffixText: 'h', prefixIcon: Icon(Icons.bedtime_outlined)),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _notes,
              maxLength: 1000,
              validator: (v) => Validators.maxLength(v, 'Notes', 1000),
              maxLines: 5,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Energy, stress, what went well today...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.wellness),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check),
              label: const Text('Save entry'),
            ),
          ],
        ),
      ),
    );
  }
}
