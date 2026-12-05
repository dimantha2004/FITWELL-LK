import 'package:flutter/cupertino.dart' show CupertinoDialogAction;
import 'package:flutter/material.dart';

import '../../core/enums.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../domain/stats.dart';

/// Friendly placeholder for lists with no data yet, always with a way forward.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        // Extra bottom space keeps the action button clear of a floating action button.
        padding: const EdgeInsets.fromLTRB(32, 32, 32, 112),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: scheme.primaryContainer.withValues(alpha: 0.6), shape: BoxShape.circle),
            child: Icon(icon, size: 40, color: scheme.primary),
          ),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ]),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.error_outline,
        title: 'Something went wrong',
        message: message,
        action: onRetry == null ? null : OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
      );
}

/// Small coloured tile with an icon, a value and a caption.
class StatTile extends StatelessWidget {
  const StatTile(
      {super.key, required this.icon, required this.value, required this.label, required this.color, this.vertical = false});

  final IconData icon;
  final String value;
  final String label;
  final Color color;

  /// Icon above the text, for narrow tiles (three in a row).
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final valueText = Text(value, style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis);
    final labelText = Text(label,
        style: t.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        maxLines: 2,
        overflow: TextOverflow.ellipsis);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(14)),
      child: vertical
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              valueText,
              labelText,
            ])
          : Row(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [valueText, labelText])),
            ]),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 0, 8),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
        ]),
      );
}

/// Shows that a record has not reached the server yet.
class UnsyncedDot extends StatelessWidget {
  const UnsyncedDot({super.key, required this.synced});
  final bool synced;

  @override
  Widget build(BuildContext context) => synced
      ? const SizedBox.shrink()
      : Tooltip(
          message: 'Saved on this device, waiting to sync',
          child: Icon(Icons.cloud_upload_outlined, size: 16, color: AppColors.warning),
        );
}

/// Goal card with icon, gradient progress bar, status and time left.
class GoalProgressCard extends StatelessWidget {
  const GoalProgressCard({super.key, required this.progress, this.onTap, this.trailing, this.compact = false});

  final GoalProgress progress;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final g = progress.goal;
    final (statusText, statusColor) = switch (progress.status) {
      GoalStatus.completed => ('Completed', AppColors.success),
      GoalStatus.overdue => ('Ended', AppColors.danger),
      GoalStatus.active => ('${plural(progress.daysLeft(DateTime.now()), 'day')} left', AppColors.goals),
    };
    final currentText = progress.type == GoalType.weight && progress.current == 0
        ? 'No weight logged'
        : '${formatNumber(progress.current)} / ${formatNumber(g.targetValue)} ${g.unit}';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.goals.withValues(alpha: 0.15),
                child: Icon(progress.type.icon, color: AppColors.goals, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                        child: Text(g.title,
                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 6),
                    UnsyncedDot(synced: g.synced),
                  ]),
                  Text(currentText, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ]),
              ),
              ?trailing,
            ]),
            const SizedBox(height: 12),
            _GradientBar(value: progress.fraction, color: progress.status == GoalStatus.completed ? AppColors.success : AppColors.goals),
            const SizedBox(height: 8),
            Row(children: [
              Text('${progress.percent}%', style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(statusText, style: theme.textTheme.labelSmall?.copyWith(color: statusColor, fontWeight: FontWeight.w600)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _GradientBar extends StatelessWidget {
  const _GradientBar({required this.value, required this.color});
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 10,
          child: Stack(children: [
            Container(color: Theme.of(context).colorScheme.surfaceContainerHighest),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => FractionallySizedBox(
                widthFactor: v,
                heightFactor: 1, // without this the fill gets loose constraints and collapses to 0 px
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    gradient: LinearGradient(colors: [color.withValues(alpha: 0.6), color]),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

/// Row of five emoji buttons for choosing a mood (1-5).
class MoodSelector extends StatelessWidget {
  const MoodSelector({super.key, required this.value, required this.onChanged});
  final int? value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 1; i <= 5; i++)
          Semantics(
            button: true,
            selected: value == i,
            label: moodLabels[i - 1],
            child: GestureDetector(
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: value == i ? AppColors.wellness.withValues(alpha: 0.15) : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  border: Border.all(color: value == i ? AppColors.wellness : Colors.transparent, width: 2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(children: [
                  AnimatedScale(
                    scale: value == i ? 1.2 : 1,
                    duration: const Duration(milliseconds: 200),
                    child: Text(moodEmojis[i - 1], style: const TextStyle(fontSize: 24)),
                  ),
                  const SizedBox(height: 2),
                  Text(moodLabels[i - 1], style: Theme.of(context).textTheme.labelSmall, maxLines: 1),
                ]),
              ),
            ),
          ),
      ],
    );
  }
}

/// Confirmation dialog for destructive actions, in the style of the platform. Returns true when confirmed.
Future<bool> confirmDelete(BuildContext context, String what) async =>
    await showAdaptiveDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog.adaptive(
        title: Text('Delete $what?'),
        content: const Text('This cannot be undone.'),
        actions: Theme.of(ctx).platform == TargetPlatform.iOS
            ? [
                CupertinoDialogAction(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                CupertinoDialogAction(
                    isDestructiveAction: true, onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
              ]
            : [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(80, 40)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete'),
                ),
              ],
      ),
    ) ??
    false;

void showSnack(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.danger : null,
    ));
}
