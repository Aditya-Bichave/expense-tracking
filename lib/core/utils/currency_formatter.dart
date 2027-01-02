import 'package:intl/intl.dart';

class CurrencyFormatter {
  static final Map<String, Map<String, NumberFormat>> _cache = {};
  static final _isoCode = RegExp(r'^[A-Z]{3}$');

  /// Formats a double amount into a currency string.
  ///
  /// Uses the provided [currencySymbol] if not null, otherwise defaults to '$'.
  /// Uses the specified [locale] for formatting rules (e.g., decimal separators).
  /// Without one, rupees are grouped the Indian way (₹1,00,000.00) and
  /// everything else the American way.
  static String format(
    double amount,
    String? currencySymbol, {
    String? locale,
  }) {
    // Handle null or empty symbol - default to '$'
    final symbolToUse = (currencySymbol == null || currencySymbol.isEmpty)
        ? '\$'
        : currencySymbol;
    // Groups store a code such as INR, where settings store the symbol.
    final code = _isoCode.hasMatch(symbolToUse) ? symbolToUse : null;
    locale ??= symbolToUse == '₹' || code == 'INR' ? 'en_IN' : 'en_US';
    final decimalDigits = symbolToUse == '¥' ? 0 : 2; // the yen has no cents

    try {
      var localeCache = _cache[locale];
      if (localeCache == null) {
        localeCache = {};
        _cache[locale] = localeCache;
      }

      var currencyFormat = localeCache[symbolToUse];
      if (currencyFormat == null) {
        currencyFormat = code != null
            ? NumberFormat.simpleCurrency(locale: locale, name: code)
            : NumberFormat.currency(
                locale: locale,
                symbol: symbolToUse,
                decimalDigits: decimalDigits,
              );
        localeCache[symbolToUse] = currencyFormat;
      }

      return currencyFormat.format(amount);
    } catch (e) {
      // Fallback in case of intl error (e.g., invalid locale)
      // Consider logging this error
      return "$symbolToUse${amount.toStringAsFixed(decimalDigits)}";
    }
  }
}
