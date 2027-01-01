import 'package:expense_tracker/core/utils/currency_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseCurrency', () {
    test('parses US formatted numbers', () {
      expect(parseCurrency('1234.56', 'en_US'), 1234.56);
      expect(parseCurrency('1,234.56', 'en_US'), 1234.56);
      expect(parseCurrency('\$1,234.56', 'en_US'), 1234.56);
    });

    test('reads one or two digits after a comma as decimals', () {
      for (final locale in ['en_US', 'US', 'de_DE']) {
        expect(parseCurrency('12,50', locale), 12.5);
        expect(parseCurrency('12,5', locale), 12.5);
        expect(parseCurrency('1.234,56 €', locale), 1234.56);
        expect(parseCurrency('-12,50', locale), -12.5);
        expect(parseCurrency(',50', locale), 0.5);
      }
    });

    test('keeps three digits after a comma as thousands', () {
      expect(parseCurrency('1,234', 'en_US'), 1234);
      expect(parseCurrency('12,34,567.80', 'en_IN'), 1234567.8);
    });

    test('parses numbers when locale is a country code', () {
      expect(
        parseCurrency('1,234.56', 'US'),
        1234.56,
      ); // Should normalize to en_US
    });

    test('returns NaN for invalid input', () {
      expect(parseCurrency('abc', 'en_US'), isNaN);
    });
  });
}
