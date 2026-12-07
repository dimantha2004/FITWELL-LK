import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/local/database.dart';
import '../state/auth_controller.dart';
import 'screens/auth/auth_screens.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/goals/goal_screens.dart';
import 'screens/hydration/hydration_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/wellness/wellness_screens.dart';
import 'screens/workouts/plan_screens.dart';
import 'screens/workouts/session_form_screen.dart';
import 'screens/workouts/workouts_screen.dart';
import 'widgets/sync_status.dart';

/// Five tabs in a [StatefulShellRoute]; signed-out users are redirected to login.
final routerProvider = Provider<GoRouter>((ref) {
  final authChanges = ValueNotifier(0);
  ref.listen(authControllerProvider, (_, _) => authChanges.value++);
  ref.onDispose(authChanges.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: authChanges,
    redirect: (context, state) {
      final signedIn = ref.read(authControllerProvider).isSignedIn;
      final onAuthPage = state.matchedLocation == '/login' || state.matchedLocation == '/register';
      if (!signedIn) return onAuthPage ? null : '/login';
      if (onAuthPage) return '/home';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => HomeShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const DashboardScreen())]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/workouts',
              builder: (_, s) => WorkoutsScreen(initialTab: s.uri.queryParameters['tab'] == '1' ? 1 : 0),
            ),
          ]),
          StatefulShellBranch(routes: [GoRoute(path: '/water', builder: (_, _) => const HydrationScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/journal', builder: (_, _) => const WellnessScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/goals', builder: (_, _) => const GoalsScreen())]),
        ],
      ),
      GoRoute(path: '/profile', builder: (_, _) => const ProfileScreen()),
      GoRoute(path: '/plans/new', builder: (_, _) => const PlanFormScreen()),
      GoRoute(path: '/plans/:id', builder: (_, s) => PlanDetailScreen(planId: s.pathParameters['id']!)),
      GoRoute(path: '/plans/:id/edit', builder: (_, s) => PlanFormScreen(existing: s.extra as WorkoutPlan?)),
      GoRoute(path: '/sessions/new', builder: (_, s) => SessionFormScreen(planId: s.uri.queryParameters['planId'])),
      GoRoute(path: '/sessions/:id/edit', builder: (_, s) => SessionFormScreen(existing: s.extra as WorkoutSession?)),
      GoRoute(path: '/journal/new', builder: (_, _) => const WellnessFormScreen()),
      GoRoute(path: '/journal/:id/edit', builder: (_, s) => WellnessFormScreen(existing: s.extra as WellnessRecord?)),
      GoRoute(path: '/goals/new', builder: (_, _) => const GoalFormScreen()),
      GoRoute(path: '/goals/:id/edit', builder: (_, s) => GoalFormScreen(existing: s.extra as FitnessGoal?)),
    ],
  );
});

class HomeShell extends ConsumerWidget {
  const HomeShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Column(children: [
        const OfflineBanner(),
        // The banner already covers the status bar, so the app bar below must not reserve that space again.
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: ref.watch(offlineNoticeProvider) != null,
            child: shell,
          ),
        ),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(
              icon: Icon(Icons.fitness_center_outlined), selectedIcon: Icon(Icons.fitness_center), label: 'Workouts'),
          NavigationDestination(icon: Icon(Icons.water_drop_outlined), selectedIcon: Icon(Icons.water_drop), label: 'Water'),
          NavigationDestination(
              icon: Icon(Icons.self_improvement_outlined), selectedIcon: Icon(Icons.self_improvement), label: 'Journal'),
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Goals'),
        ],
      ),
    );
  }
}
