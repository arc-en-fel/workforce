class Validators {
  static String? requiredText(
    String? value, {
    String label = 'This field',
    int min = 1,
    int max = 120,
  }) {
    final text = value?.trim() ?? '';
    if (text.length < min) {
      return '$label must contain at least $min characters.';
    }
    if (text.length > max) {
      return '$label must contain no more than $max characters.';
    }
    return null;
  }

  static String? email(String? value, {bool required = true}) {
    final text = value?.trim() ?? '';
    if (!required && text.isEmpty) return null;
    if (text.length > 254 ||
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? code(String? value) =>
      RegExp(r'^[A-Za-z0-9_-]{1,30}$').hasMatch(value?.trim() ?? '')
      ? null
      : 'Use 1–30 letters, numbers, hyphens or underscores.';

  static String? phone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    return RegExp(r'^[+0-9 ()-]{5,30}$').hasMatch(text)
        ? null
        : 'Enter a valid phone number.';
  }

  static String? password(String? value) {
    if (value == null || value.length < 12) {
      return 'Use at least 12 characters.';
    }
    if (value.length > 128) return 'Use no more than 128 characters.';
    return null;
  }
}
