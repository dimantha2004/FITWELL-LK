/// Form validators. They mirror the Bean Validation rules on the backend so
/// invalid data is caught on the phone, even when offline.
class Validators {
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? required(String? v, String field, {required int max}) =>
      (v == null || v.trim().isEmpty) ? '$field is required' : maxLength(v, field, max);

  /// Counts UTF-16 units like the server does; a TextField's maxLength counts visible characters.
  static String? maxLength(String? v, String field, int max) =>
      (v?.trim().length ?? 0) > max ? '$field is too long' : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return 'Email is required';
    if (!_email.hasMatch(v.trim())) return 'Enter a valid email address';
    return maxLength(v, 'Email', 150);
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return 'Password is required';
    if (v.length < 8) return 'Use at least 8 characters';
    if (v.length > 72) return 'Password is too long';
    if (!RegExp(r'[A-Za-z]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) {
      return 'Include at least one letter and one number';
    }
    return null;
  }

  static String? name(String? v) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return 'Name is required';
    if (t.length < 2) return 'Name is too short';
    if (t.length > 100) return 'Name is too long';
    return null;
  }

  /// Integer in [min, max]. Empty is allowed when [optional].
  static String? intRange(String? v, int min, int max, {String field = 'Value', bool optional = false}) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return optional ? null : '$field is required';
    final n = int.tryParse(t);
    if (n == null) return 'Enter a whole number';
    if (n < min || n > max) return '$field must be between $min and $max';
    return null;
  }

  static String? doubleRange(String? v, double min, double max, {String field = 'Value', bool optional = false}) {
    final t = v?.trim() ?? '';
    if (t.isEmpty) return optional ? null : '$field is required';
    final n = double.tryParse(t);
    if (n == null || !n.isFinite) return 'Enter a number';
    if (n < min || n > max) return '$field must be between ${_fmt(min)} and ${_fmt(max)}';
    return null;
  }

  static String _fmt(double d) => d == d.roundToDouble() ? d.toInt().toString() : d.toString();
}
