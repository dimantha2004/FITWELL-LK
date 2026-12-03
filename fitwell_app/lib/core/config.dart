/// Set the backend with --dart-define=API_BASE_URL=... (10.0.2.2 is the emulator's alias for this PC).
class AppConfig {
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080/api',
  );

  static const connectTimeout = Duration(seconds: 8);
  static const receiveTimeout = Duration(seconds: 15);

  static const syncRetryInterval = Duration(seconds: 45);
}
