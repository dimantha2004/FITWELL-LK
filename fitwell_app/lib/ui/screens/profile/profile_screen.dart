import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/formatters.dart';
import '../../../core/theme.dart';
import '../../../core/validators.dart';
import '../../../data/local/database.dart';
import '../../../state/auth_controller.dart';
import '../../../state/core_providers.dart';
import '../../../state/feature_providers.dart';
import '../../../state/sync_controller.dart';
import '../../widgets/common.dart';

/// Profile, hydration goal, synchronisation details and sign-out.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final sync = ref.watch(syncControllerProvider);
    final ops = ref.watch(pendingOpsProvider).value ?? const <PendingOp>[];
    final online = ref.watch(connectivityProvider).value ?? false;
    final failed = ops.where((o) => o.attempts > 0).toList();
    final queued = ops.where((o) => o.attempts == 0).toList();
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile & sync')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    (profile?.fullName.isNotEmpty ?? false) ? profile!.fullName.characters.first.toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white, fontSize: 22),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(profile?.fullName ?? '', style: t.titleMedium),
                    Text(profile?.email ?? '', style: t.bodySmall),
                  ]),
                ),
                IconButton(
                  tooltip: 'Edit profile',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => showDialog(context: context, builder: (_) => const _EditProfileDialog()),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.water_drop, color: AppColors.water),
              title: const Text('Daily water goal'),
              trailing: Text(formatMl(profile?.dailyWaterGoalMl ?? 2500), style: t.titleSmall),
              onTap: () => showDialog(context: context, builder: (_) => const _EditProfileDialog()),
            ),
          ),
          const SectionHeader('Synchronisation'),
          Card(
            child: Column(children: [
              ListTile(
                leading: Icon(online ? Icons.wifi : Icons.wifi_off, color: online ? AppColors.success : AppColors.warning),
                title: Text(online ? 'Network available' : 'No network connection'),
                subtitle: Text(sync.message ?? _phaseText(sync.phase)),
              ),
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('Last successful sync'),
                subtitle: Text(sync.lastSyncedAt == null
                    ? 'Never'
                    : '${formatDay(sync.lastSyncedAt!)} at ${formatTime(sync.lastSyncedAt!)}'),
              ),
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text('${queued.length} change(s) waiting to upload'),
                subtitle: Text(queued.isNotEmpty
                    ? _describe(queued)
                    : failed.isEmpty
                        ? 'Everything on this phone is backed up'
                        : '${plural(failed.length, 'change')} rejected by the server, see below'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: sync.phase == SyncPhase.syncing
                        ? null
                        : () async {
                            final report = await ref.read(syncControllerProvider.notifier).sync();
                            if (!context.mounted) return;
                            final s = ref.read(syncControllerProvider);
                            showSnack(
                              context,
                              report == null
                                  ? (s.message ?? 'Sync did not complete')
                                  : 'Synced: ${report.pushed} sent'
                                      '${report.conflicts > 0 ? ', ${report.conflicts} conflict(s) resolved' : ''}'
                                      '${report.failed > 0 ? ', ${report.failed} rejected' : ''}',
                              error: report == null || report.failed > 0,
                            );
                          },
                    icon: sync.phase == SyncPhase.syncing
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync),
                    label: const Text('Sync now'),
                  ),
                ),
              ),
            ]),
          ),
          if (failed.isNotEmpty) ...[
            const SectionHeader('Rejected changes'),
            Card(
              child: Column(children: [
                for (final op in failed)
                  ListTile(
                    leading: const Icon(Icons.error_outline, color: AppColors.danger),
                    title: Text('${op.operation} ${op.resource}'),
                    subtitle: Text(op.lastError ?? 'Unknown error'),
                    trailing: IconButton(
                      tooltip: 'Discard this change',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        await ref.read(databaseProvider).removeOp(op.id);
                        ref.read(syncControllerProvider.notifier).sync();
                      },
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      await ref.read(databaseProvider).retryFailedOps();
                      ref.read(syncControllerProvider.notifier).sync();
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry all'),
                  ),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 20),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => _logout(context, ref, ops.length),
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  String _phaseText(SyncPhase p) => switch (p) {
        SyncPhase.idle => 'Up to date',
        SyncPhase.syncing => 'Syncing...',
        SyncPhase.offline => 'Offline - changes are queued',
        SyncPhase.error => 'Last sync failed',
      };

  String _describe(List<PendingOp> ops) {
    final counts = <String, int>{};
    for (final o in ops) {
      counts['${o.operation} ${o.resource}'] = (counts['${o.operation} ${o.resource}'] ?? 0) + 1;
    }
    return counts.entries.map((e) => '${e.value}× ${e.key}').join(', ');
  }

  Future<void> _logout(BuildContext context, WidgetRef ref, int pending) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(pending == 0
            ? 'Your data stays on this phone, so you can sign in again even without internet. '
                'It is removed if a different account signs in here.'
            : 'You have $pending change(s) that have not been uploaded yet. They stay on this phone and upload '
                'when you sign in again, but they are lost if a different account signs in here first.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).logout();
  }
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  const _EditProfileDialog();

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: ref.read(profileRepositoryProvider).current.fullName);
  late final _goal = TextEditingController(text: '${ref.read(profileRepositoryProvider).current.dailyWaterGoalMl}');

  @override
  void dispose() {
    _name.dispose();
    _goal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Edit profile'),
        content: Form(
          key: _form,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _name,
              validator: Validators.name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _goal,
              keyboardType: TextInputType.number,
              validator: (v) => Validators.intRange(v, 500, 8000, field: 'Water goal'),
              decoration: const InputDecoration(labelText: 'Daily water goal', suffixText: 'ml'),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(80, 40)),
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              await ref.read(profileRepositoryProvider)
                  .update(fullName: _name.text.trim(), dailyWaterGoalMl: int.parse(_goal.text.trim()));
              if (context.mounted) {
                Navigator.pop(context);
                showSnack(context, 'Profile updated');
              }
            },
            child: const Text('Save'),
          ),
        ],
      );
}
