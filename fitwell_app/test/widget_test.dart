import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:fitwell_app/core/theme.dart';
import 'package:fitwell_app/data/local/database.dart';
import 'package:fitwell_app/data/repositories/auth_repository.dart';
import 'package:fitwell_app/data/repositories/profile_repository.dart';
import 'package:fitwell_app/main.dart';
import 'package:fitwell_app/state/auth_controller.dart';
import 'package:fitwell_app/state/core_providers.dart';
import 'package:fitwell_app/state/feature_providers.dart';
import 'package:fitwell_app/state/sync_controller.dart';
import 'package:fitwell_app/ui/screens/auth/auth_screens.dart';
import 'package:fitwell_app/ui/screens/goals/goal_screens.dart';
import 'package:fitwell_app/ui/screens/hydration/hydration_screen.dart';
import 'package:fitwell_app/ui/screens/profile/profile_screen.dart';
import 'package:fitwell_app/ui/screens/wellness/wellness_screens.dart';
import 'package:fitwell_app/ui/screens/workouts/workouts_screen.dart';
import 'package:fitwell_app/domain/stats.dart';
import 'package:fitwell_app/ui/widgets/common.dart';
import 'package:fitwell_app/ui/widgets/progress_ring.dart';
import 'package:fitwell_app/ui/widgets/sync_status.dart';
import 'package:flutter/cupertino.dart' show CupertinoAlertDialog;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {List overrides = const []}) => ProviderScope(
      overrides: [...overrides],
      child: MaterialApp(theme: AppTheme.light(), home: child),
    );

void main() {
  testWidgets('login form shows validation errors and does not submit empty fields', (tester) async {
    await tester.pumpWidget(_app(const LoginScreen()));
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();

    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-email')), 'not-an-email');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pump();
    expect(find.text('Enter a valid email address'), findsOneWidget);
  });

  testWidgets('custom ProgressRing animates to its value and shows its child', (tester) async {
    await tester.pumpWidget(_app(const Scaffold(
      body: Center(child: ProgressRing(value: 0.4, color: AppColors.water, semanticsLabel: 'Water', child: Text('40%'))),
    )));
    await tester.pumpAndSettle();
    expect(find.text('40%'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Water')), findsOneWidget);
  });

  testWidgets('goal progress bar fill is drawn at the right size (regression)', (tester) async {
    final now = DateTime(2026, 11, 23);
    final goal = FitnessGoal(
        id: 'g', title: 'Run 50 km', goalType: 'CUSTOM', targetValue: 50, currentValue: 25, unit: 'km',
        startDate: now, targetDate: now.add(const Duration(days: 30)), createdAt: now, updatedAt: now, synced: true);
    await tester.pumpWidget(_app(Scaffold(
      body: SizedBox(width: 300, child: GoalProgressCard(
          progress: GoalProgress(goal: goal, current: 25, fraction: 0.5, status: GoalStatus.active))),
    )));
    await tester.pumpAndSettle();
    final fill = tester.getSize(find.byWidgetPredicate(
        (w) => w is DecoratedBox && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).gradient != null));
    expect(fill.height, 10, reason: 'fill used to collapse to 0 px high');
    expect(fill.width, greaterThan(100));
    expect(find.text('50%'), findsOneWidget);
  });

  testWidgets('journal form shows the sleep error with the mood error and clears it when corrected', (tester) async {
    tester.view.physicalSize = const Size(400, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const WellnessFormScreen()));
    final sleep = find.byType(TextFormField).at(1);
    await tester.enterText(sleep, '30');
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(find.text('Please choose your mood'), findsOneWidget);
    expect(find.text('Sleep must be between 0 and 24'), findsOneWidget);

    await tester.enterText(sleep, '7.5');
    await tester.pumpAndSettle();
    expect(find.text('Sleep must be between 0 and 24'), findsNothing);
  });

  testWidgets('workouts screen reads plans from the local database and filters them', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // closeStreamsSynchronously: widget tests have no real event loop to finish open stream queries on close.
    final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
    final now = DateTime.now().toUtc();
    // Real database I/O must run outside the widget tester's fake-async zone.
    await tester.runAsync(() async {
      for (final (name, diff) in [('Morning Run', 'BEGINNER'), ('Heavy Lifting', 'ADVANCED')]) {
        await db.into(db.workoutPlans).insert(WorkoutPlan(
            id: name, name: name, category: 'STRENGTH', difficulty: diff, durationMinutes: 30,
            exercises: const [], createdAt: now, updatedAt: now, synced: true));
      }
    });

    await tester.pumpWidget(_app(const WorkoutsScreen(), overrides: [
      databaseProvider.overrideWithValue(db),
      sharedPrefsProvider.overrideWithValue(prefs),
      connectivityProvider.overrideWith((ref) => Stream.value(true)),
    ]));
    await _settle(tester);
    expect(find.text('Morning Run'), findsOneWidget);
    expect(find.text('Heavy Lifting'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Advanced'));
    await _settle(tester);
    expect(find.text('Morning Run'), findsNothing);
    expect(find.text('Heavy Lifting'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'zzz');
    await _settle(tester);
    expect(find.text('No matching plans'), findsOneWidget);

    await tester.pumpWidget(const SizedBox()); // dispose streams before closing the db
    await tester.runAsync(db.close);
  });

  testWidgets('every tab lays out on a small phone and a tablet, in light and dark theme', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    // Real glyph widths: the default test font draws every character as a wide square.
    await tester.runAsync(() async {
      final poppins = FontLoader('Poppins');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        poppins.addFont(rootBundle.load('assets/fonts/Poppins-$w.ttf'));
      }
      await poppins.load();
    });
    tester.view.devicePixelRatio = 1;
    for (final size in const [Size(360, 640), Size(800, 1280), Size(1280, 800)]) {
      for (final brightness in Brightness.values) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        final (db, overrides) = await _offlineApp();
        await tester.pumpWidget(ProviderScope(overrides: [...overrides], child: const FitWellApp()));
        await _settle(tester);
        expect(Theme.of(tester.element(find.byType(NavigationBar))).brightness, brightness);
        for (final tab in ['Workouts', 'Water', 'Journal', 'Goals']) {
          await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
          await _settle(tester);
        }
        expect(tester.takeException(), isNull, reason: 'layout overflow at $size, $brightness');
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(db.close);
      }
    }
  });

  testWidgets('offline banner leaves no empty status-bar gap above the app bar', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 120); // 40 dp status bar at the default ratio of 3
    addTearDown(tester.view.reset);
    final (db, overrides) = await _offlineApp();
    await tester.pumpWidget(ProviderScope(overrides: [...overrides], child: const FitWellApp()));
    await _settle(tester);

    expect(find.textContaining('You are offline'), findsOneWidget);
    final bannerBottom = tester.getBottomLeft(find.byType(OfflineBanner)).dy;
    final titleTop = tester.getTopLeft(find.textContaining('Good ')).dy;
    expect(titleTop - bannerBottom, lessThan(30), reason: 'the status bar height used to be reserved twice');

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('profile does not call the phone backed up while a change is rejected', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final (db, overrides) = await _offlineApp();
    await tester.runAsync(() async {
      await db.enqueue('plans', 'p', 'create', {});
      await db.markOpFailed((await db.sendableOps()).single, 'Name is too long');
    });
    await tester.pumpWidget(_app(const ProfileScreen(), overrides: overrides));
    await _settle(tester);

    expect(find.text('Everything on this phone is backed up'), findsNothing);
    expect(find.text('1 change rejected by the server, see below'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(db.close);
  });

  testWidgets('today moves on when the app is reopened on another day', (tester) async {
    var now = DateTime(2026, 11, 30, 22);
    final container = ProviderContainer(overrides: [clockProvider.overrideWithValue(() => now)]);
    container.listen(todayProvider, (_, _) {});
    expect(container.read(todayProvider), DateTime(2026, 11, 30));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    now = DateTime(2026, 12, 1, 7);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(container.read(todayProvider), DateTime(2026, 12, 1));
    container.dispose();
  });

  testWidgets('a target weight above 400 kg is refused', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 11, 23);
    final goal = FitnessGoal(
        id: 'g', title: 'Reach 70 kg', goalType: 'WEIGHT', targetValue: 70, currentValue: 0, unit: 'kg',
        startDate: now, targetDate: now, createdAt: now, updatedAt: now, synced: true);
    await tester.pumpWidget(_app(GoalFormScreen(existing: goal)));
    await tester.enterText(find.widgetWithText(TextFormField, 'Target weight'), '500');
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(find.text('Target must be between 20 and 400'), findsOneWidget);
  });

  testWidgets('a drink with a future time is refused', (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    addTearDown(tester.view.reset);
    final later = DateTime.now().add(const Duration(hours: 2));
    final drink = HydrationRecord(
        id: 'h', amountMl: 250, drinkType: 'THAMBILI', loggedAt: later, createdAt: later, updatedAt: later, synced: true);
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(onPressed: () => showHydrationSheet(context, existing: drink), child: const Text('open')),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('King coconut'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('A drink cannot be logged in the future'), findsOneWidget);
  });

  testWidgets('the drink sheet fits a small screen with the keyboard open and in landscape', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final (size, keyboard) in [(const Size(360, 640), 260.0), (const Size(740, 360), 0.0)]) {
      tester.view.physicalSize = size;
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpWidget(_app(Builder(
        key: UniqueKey(),
        builder: (context) => Scaffold(
          body: TextButton(onPressed: () => showHydrationSheet(context), child: const Text('open')),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'overflow at $size');
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Save').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a drink deleted in the sheet of a past day disappears from that sheet', (tester) async {
    tester.view.physicalSize = const Size(800, 2500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    final drink = HydrationRecord(
        id: 'h', amountMl: 250, drinkType: 'WATER', loggedAt: yesterday, createdAt: yesterday, updatedAt: yesterday, synced: true);
    final records = StreamController<List<HydrationRecord>>();
    addTearDown(records.close);
    await tester.pumpWidget(_app(const HydrationScreen(), overrides: [
      sharedPrefsProvider.overrideWithValue(prefs),
      syncControllerProvider.overrideWith(_NoSync.new),
      pendingOpsProvider.overrideWith((ref) => Stream.value(const [])),
      profileProvider.overrideWith((ref) => Stream.value(const Profile(fullName: 'T', email: 't@t.lk', dailyWaterGoalMl: 2500))),
      hydrationProvider.overrideWith((ref) => records.stream),
    ]));
    Future<void> settle() async {
      // The bottle's wave never stops, so pumpAndSettle would time out.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    records.add([drink]);
    await settle();
    await tester.tap(find.text('Yesterday'));
    await settle();
    expect(find.text('250 ml water'), findsOneWidget);
    records.add([]);
    await settle();
    expect(find.text('250 ml water'), findsNothing);
    expect(find.text('No drinks logged on this day'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the delete dialog follows the platform: Cupertino on iOS, Material on Android', (tester) async {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light().copyWith(platform: platform),
        home: Builder(
          builder: (context) => TextButton(onPressed: () => confirmDelete(context, 'this plan'), child: const Text('go')),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      final ios = platform == TargetPlatform.iOS;
      expect(find.byType(CupertinoAlertDialog), ios ? findsOneWidget : findsNothing);
      expect(find.byType(FilledButton), ios ? findsNothing : findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
  });
}

/// Signed-in app with an in-memory database, no network and no syncing.
Future<(AppDatabase, List)> _offlineApp() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final db = AppDatabase(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));
  return (
    db,
    [
      databaseProvider.overrideWithValue(db),
      sharedPrefsProvider.overrideWithValue(prefs),
      initialSessionProvider.overrideWithValue(const AuthSession(token: 't', userId: 1, email: 'a@b.lk')),
      connectivityProvider.overrideWith((ref) => Stream.value(false)),
      syncControllerProvider.overrideWith(_NoSync.new),
    ]
  );
}

class _NoSync extends SyncController {
  @override
  SyncState build() => const SyncState(phase: SyncPhase.offline);
}

/// Lets drift's real async queries complete, then rebuilds.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}
