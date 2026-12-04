import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/auth_repository.dart';
import 'core_providers.dart';

class AuthState {
  const AuthState({this.session, this.notice});
  final AuthSession? session;

  /// Message to show on the login screen, e.g. after the session expired.
  final String? notice;

  bool get isSignedIn => session != null;
}

/// Session restored from secure storage in main() before the first frame.
final initialSessionProvider = Provider<AuthSession?>((ref) => null);

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => AuthState(session: ref.read(initialSessionProvider));

  /// Throws ApiException with a user-friendly message on failure.
  Future<void> login(String email, String password) async {
    final session = await ref.read(authRepositoryProvider).login(email, password);
    state = AuthState(session: session);
  }

  Future<void> register(String fullName, String email, String password) async {
    final session = await ref.read(authRepositoryProvider).register(fullName, email, password);
    state = AuthState(session: session);
  }

  Future<void> logout() async {
    await ref.read(authRepositoryProvider).logout();
    state = const AuthState(notice: 'You have been signed out.');
  }

  /// Called by the API client when the server rejects the token.
  Future<void> sessionExpired() async {
    if (state.session == null) return;
    await ref.read(authRepositoryProvider).expire();
    state = const AuthState(
        notice: 'Your session has expired. Sign in again - your unsynced changes are kept on this device.');
  }
}
