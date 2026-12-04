import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local/database.dart';
import '../data/remote/api_client.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/feature_repositories.dart';
import '../data/repositories/profile_repository.dart';
import '../data/sync/sync_engine.dart';
import 'auth_controller.dart';
import 'sync_controller.dart';

/// Loaded in main() before runApp and injected with an override.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('override in main'));

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient(
      token: () => ref.read(authControllerProvider).session?.token,
      onUnauthorized: () => ref.read(authControllerProvider.notifier).sessionExpired(),
    ));

/// True when there is a network interface; the server may still be unreachable.
final connectivityProvider = StreamProvider<bool>((ref) async* {
  final c = Connectivity();
  bool online(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
  yield online(await c.checkConnectivity());
  yield* c.onConnectivityChanged.map(online);
});

// Local writes notify the sync controller.
void Function() _notifySync(Ref ref) => () => ref.read(syncControllerProvider.notifier).schedule();

final planRepositoryProvider = Provider((ref) => PlanRepository(ref.watch(databaseProvider), _notifySync(ref)));
final sessionRepositoryProvider = Provider((ref) => SessionRepository(ref.watch(databaseProvider), _notifySync(ref)));
final hydrationRepositoryProvider =
    Provider((ref) => HydrationRepository(ref.watch(databaseProvider), _notifySync(ref)));
final wellnessRepositoryProvider = Provider((ref) => WellnessRepository(ref.watch(databaseProvider), _notifySync(ref)));
final goalRepositoryProvider = Provider((ref) => GoalRepository(ref.watch(databaseProvider), _notifySync(ref)));
final profileRepositoryProvider = Provider(
    (ref) => ProfileRepository(ref.watch(sharedPrefsProvider), ref.watch(databaseProvider), _notifySync(ref)));

final authRepositoryProvider = Provider((ref) => AuthRepository(
      ref.watch(apiClientProvider),
      ref.watch(secureStorageProvider),
      ref.watch(sharedPrefsProvider),
      ref.watch(databaseProvider),
      ref.watch(profileRepositoryProvider),
    ));

final syncEngineProvider = Provider((ref) => SyncEngine(ref.watch(databaseProvider), ref.watch(apiClientProvider), [
      // Order matters for the pull: plans before sessions that reference them.
      ref.watch(profileRepositoryProvider),
      ref.watch(planRepositoryProvider),
      ref.watch(sessionRepositoryProvider),
      ref.watch(hydrationRepositoryProvider),
      ref.watch(wellnessRepositoryProvider),
      ref.watch(goalRepositoryProvider),
    ]));

final pendingOpsProvider = StreamProvider<List<PendingOp>>((ref) => ref.watch(databaseProvider).watchOps());
