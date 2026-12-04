import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/config.dart';
import '../data/remote/api_client.dart';
import '../data/sync/sync_engine.dart';
import 'auth_controller.dart';
import 'core_providers.dart';

enum SyncPhase { idle, syncing, offline, error }

class SyncState {
  const SyncState({this.phase = SyncPhase.idle, this.lastSyncedAt, this.message});
  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? message;

  SyncState copyWith({SyncPhase? phase, DateTime? lastSyncedAt, String? message}) =>
      SyncState(phase: phase ?? this.phase, lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt, message: message);
}

final syncControllerProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);

/// Syncs after local changes, on reconnect, on resume, on a retry timer and on demand.
class SyncController extends Notifier<SyncState> {
  Timer? _debounce;
  Timer? _retry;
  bool _running = false;
  bool _again = false;

  @override
  SyncState build() {
    ref.listen<AsyncValue<bool>>(connectivityProvider, (prev, next) {
      final online = next.value ?? false;
      if (!online) {
        state = state.copyWith(phase: SyncPhase.offline, message: 'No internet connection');
      } else if (prev?.value != true) {
        sync();
      }
    });
    ref.listen(authControllerProvider, (prev, next) {
      if (next.isSignedIn && prev?.isSignedIn != true) sync();
      if (!next.isSignedIn) {
        ref.read(sharedPrefsProvider).remove(_kLastSync);
        state = const SyncState();
      }
    });

    _retry = Timer.periodic(AppConfig.syncRetryInterval, (_) async {
      final ops = await ref.read(databaseProvider).sendableOps();
      if (ops.isNotEmpty || state.phase == SyncPhase.offline) sync();
    });
    // Changes made on another device appear as soon as the app is reopened.
    final lifecycle = AppLifecycleListener(onResume: sync);
    ref.onDispose(() {
      lifecycle.dispose();
      _debounce?.cancel();
      _retry?.cancel();
    });

    final last = ref.read(sharedPrefsProvider).getString(_kLastSync);
    if (ref.read(authControllerProvider).isSignedIn) Future.microtask(sync);
    return SyncState(lastSyncedAt: last == null ? null : DateTime.tryParse(last));
  }

  static const _kLastSync = 'sync.lastSyncedAt';

  void schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), sync);
  }

  /// Returns a short summary; errors go to [state].
  Future<SyncReport?> sync() async {
    if (!ref.read(authControllerProvider).isSignedIn) return null;
    if (_running) {
      _again = true; // something changed while syncing; run once more afterwards
      return null;
    }
    _running = true;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      final report = await ref.read(syncEngineProvider).run();
      final now = DateTime.now();
      await ref.read(sharedPrefsProvider).setString(_kLastSync, now.toIso8601String());
      state = SyncState(
        phase: SyncPhase.idle,
        lastSyncedAt: now,
        message: report.failed > 0 ? '${report.failed} change(s) were rejected by the server' : null,
      );
      return report;
    } on ApiException catch (e) {
      state = state.copyWith(phase: e.isTransient ? SyncPhase.offline : SyncPhase.error, message: e.message);
      return null;
    } catch (e) {
      state = state.copyWith(phase: SyncPhase.error, message: 'Sync failed: $e');
      return null;
    } finally {
      _running = false;
      if (_again) {
        _again = false;
        schedule();
      }
    }
  }
}
