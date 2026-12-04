import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../local/database.dart';
import '../remote/api_client.dart';
import 'synced_repository.dart';

class Profile {
  const Profile({required this.fullName, required this.email, required this.dailyWaterGoalMl});
  final String fullName;
  final String email;
  final int dailyWaterGoalMl;

  String get firstName => fullName.trim().split(RegExp(r'\s+')).first;
}

/// Name and hydration goal, kept in SharedPreferences and synced through the outbox.
class ProfileRepository implements SyncHandler {
  ProfileRepository(this.prefs, this.db, this.onLocalChange);

  final SharedPreferences prefs;
  final AppDatabase db;
  final void Function() onLocalChange;
  final _changes = StreamController<Profile>.broadcast();

  static const _kName = 'profile.fullName';
  static const _kEmail = 'profile.email';
  static const _kWaterGoal = 'profile.waterGoalMl';
  static const defaultWaterGoal = 2500;

  @override
  String get resource => 'users';

  Profile get current => Profile(
        fullName: prefs.getString(_kName) ?? '',
        email: prefs.getString(_kEmail) ?? '',
        dailyWaterGoalMl: prefs.getInt(_kWaterGoal) ?? defaultWaterGoal,
      );

  Stream<Profile> watch() async* {
    yield current;
    yield* _changes.stream;
  }

  Future<void> update({required String fullName, required int dailyWaterGoalMl}) async {
    await _store(fullName: fullName, waterGoal: dailyWaterGoalMl);
    await db.enqueue(resource, 'me', 'update', {'fullName': fullName, 'dailyWaterGoalMl': dailyWaterGoalMl});
    onLocalChange();
  }

  @override
  Future<void> applyServerRecord(Map<String, dynamic> json) => _store(
        fullName: json['fullName'] as String,
        email: json['email'] as String?,
        waterGoal: (json['dailyWaterGoalMl'] as num).toInt(),
      );

  @override
  Future<void> pull(ApiClient api) async {
    final me = await api.get('users/me') as Map<String, dynamic>;
    if (!await db.hasPending(resource, 'me')) await applyServerRecord(me);
  }

  Future<void> clear() async {
    await prefs.remove(_kName);
    await prefs.remove(_kEmail);
    await prefs.remove(_kWaterGoal);
  }

  Future<void> _store({required String fullName, String? email, required int waterGoal}) async {
    await prefs.setString(_kName, fullName);
    if (email != null) await prefs.setString(_kEmail, email);
    await prefs.setInt(_kWaterGoal, waterGoal);
    _changes.add(current);
  }
}
