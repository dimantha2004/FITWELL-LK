/// Build-time configuration.
///
/// The backend URL can be changed without editing code:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080/api
/// 10.0.2.2 is the Android emulator's alias for the development machine.
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080/api',
  );

  static const connectTimeout = Duration(seconds: 8);
  static const receiveTimeout = Duration(seconds: 15);

  /// How often the app retries synchronisation while there are unsent changes.
  static const syncRetryInterval = Duration(seconds: 45);
}
