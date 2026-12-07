import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme.dart';
import 'data/repositories/auth_repository.dart';
import 'state/auth_controller.dart';
import 'state/core_providers.dart';
import 'state/sync_controller.dart';
import 'ui/router.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load the saved session first, so the app opens on the dashboard even offline.
  final prefs = await SharedPreferences.getInstance();
  final session = await AuthRepository.readStored(const FlutterSecureStorage());

  runApp(ProviderScope(
    overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      initialSessionProvider.overrideWithValue(session),
    ],
    child: const FitWellApp(),
  ));
}

class FitWellApp extends ConsumerWidget {
  const FitWellApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the sync controller alive.
    ref.watch(syncControllerProvider.select((s) => s.phase));
    return MaterialApp.router(
      title: 'FitWell LK',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
