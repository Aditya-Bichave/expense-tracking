/// Checks and cleans what people type into the sign-in form.
abstract final class AuthInput {
  // Loose on purpose: only a mail sent there proves that an address works,
  // and strict patterns turn away real ones such as `me+bank@shop.online`.
  static final _email = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');

  static String? email(String raw) {
    final value = raw.trim();
    return _email.hasMatch(value) ? value : null;
  }

  static const minPasswordLength = 8;

  static bool isPassword(String raw) => raw.length >= minPasswordLength;

  static const _dialCodes = {
    'US': '1',
    'CA': '1',
    'GB': '44',
    'IN': '91',
    'AU': '61',
    'JP': '81',
    'CH': '41',
  };

  /// [raw] in the international form `+` and digits, or null if it cannot be
  /// a phone number. A number without a country code gets the one of
  /// [countryCode]. The eurozone has no single code, so there the user has to
  /// type it.
  static String? phone(String raw, {required String countryCode}) {
    final trimmed = raw.trim();
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    final String full;
    if (trimmed.startsWith('+')) {
      full = digits;
    } else if (digits.startsWith('00')) {
      full = digits.substring(2);
    } else {
      final local = digits.replaceFirst(RegExp(r'^0+'), '');
      final dialCode = _dialCodes[countryCode];
      if (local.length < 6 || dialCode == null) return null;
      full = '$dialCode$local';
    }
    // The longest number the standard (E.164) allows has 15 digits.
    if (full.length < 8 || full.length > 15 || full.startsWith('0')) {
      return null;
    }
    return '+$full';
  }
}
