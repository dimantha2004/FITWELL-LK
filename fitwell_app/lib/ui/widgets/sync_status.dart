import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../state/core_providers.dart';
import '../../state/sync_controller.dart';

/// Compact chip in app bars: synced / N pending / syncing / offline. Tapping opens the sync details.
class SyncStatusBadge extends ConsumerWidget {
  const SyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncControllerProvider);
    final ops = ref.watch(pendingOpsProvider).value ?? const [];
    final failed = ops.where((o) => o.attempts > 0).length;
    final pending = ops.length - failed;

    final (IconData icon, Color color, String label) = switch (sync.phase) {
      SyncPhase.syncing => (Icons.sync, AppColors.water, 'Syncing'),
      _ when failed > 0 => (Icons.sync_problem, AppColors.danger, '$failed failed'),
      SyncPhase.offline => (Icons.cloud_off, AppColors.warning, pending > 0 ? '$pending queued' : 'Offline'),
      SyncPhase.error => (Icons.sync_problem, AppColors.danger, 'Sync error'),
      SyncPhase.idle when pending > 0 => (Icons.cloud_upload_outlined, AppColors.warning, '$pending pending'),
      SyncPhase.idle => (Icons.cloud_done_outlined, AppColors.success, 'Synced'),
    };

    return Semantics(
      button: true,
      label: 'Sync status: $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => context.push('/profile'),
        // 48 dp high tap area around the smaller visible chip.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                sync.phase == SyncPhase.syncing
                    ? SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color))
                    : Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(label,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Text of the offline banner, or null while the app is online.
final offlineNoticeProvider = Provider<String?>((ref) {
  if (!(ref.watch(connectivityProvider).value ?? true)) {
    return 'You are offline. Changes are saved on this phone and will sync automatically.';
  }
  return ref.watch(syncControllerProvider).phase == SyncPhase.offline
      ? 'Cannot reach the server. Your changes are queued and will be retried.'
      : null;
});

/// Strip shown above the tabs while there is no connection or the server cannot be reached.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = ref.watch(offlineNoticeProvider);

    return AnimatedSize(
      duration: const Duration(milliseconds: 250),
      child: text != null
          ? Material(
              color: AppColors.warning.withValues(alpha: 0.15),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(children: [
                    const Icon(Icons.wifi_off, size: 18, color: AppColors.warning),
                    const SizedBox(width: 10),
                    Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
                  ]),
                ),
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}
