import 'package:expense_tracker/features/auth/domain/auth_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts real addresses, also unusual ones', () {
    for (final email in [
      'a@b.co',
      'me+bank@shop.online',
      "o'neil@sub.mail.example",
      'Ünal@post.example',
    ]) {
      expect(AuthInput.email(' $email '), email);
    }
  });

  test('rejects what cannot be an address', () {
    for (final text in ['', 'a', 'a@b', 'a b@c.de', '@c.de', 'a@c..de', 'a@']) {
      expect(AuthInput.email(text), isNull, reason: text);
    }
  });

  test('adds the country code of the chosen country', () {
    expect(AuthInput.phone('98765 43210', countryCode: 'IN'), '+919876543210');
    expect(
      AuthInput.phone('(415) 555-0100', countryCode: 'US'),
      '+14155550100',
    );
    expect(AuthInput.phone('07700 900123', countryCode: 'GB'), '+447700900123');
  });

  test('leaves international numbers alone', () {
    expect(
      AuthInput.phone('+44 7700 900123', countryCode: 'IN'),
      '+447700900123',
    );
    expect(
      AuthInput.phone('0044 7700 900123', countryCode: 'IN'),
      '+447700900123',
    );
  });

  test('does not guess a country code for the eurozone', () {
    expect(AuthInput.phone('01512 3456789', countryCode: 'EU'), isNull);
    expect(
      AuthInput.phone('+49 1512 3456789', countryCode: 'EU'),
      '+4915123456789',
    );
  });

  test('rejects what cannot be a number', () {
    for (final text in ['', 'abc', '12345', '+12', '+0123456789', '1' * 20]) {
      expect(AuthInput.phone(text, countryCode: 'IN'), isNull, reason: text);
    }
  });
}
