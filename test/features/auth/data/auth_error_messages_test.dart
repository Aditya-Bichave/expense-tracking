import 'dart:io';

import 'package:expense_tracker/features/auth/data/auth_error_messages.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('explains the usual failures in plain words', () {
    expect(
      describeAuthError(const SocketException('errno 7')),
      contains('No connection'),
    );
    for (final (code, text) in [
      ('invalid_credentials', 'don’t match'),
      ('email_not_confirmed', 'Confirm'),
      ('user_already_exists', 'already'),
      ('weak_password', 'longer'),
      ('same_password', 'already'),
      ('otp_expired', 'new one'),
      ('over_sms_send_rate_limit', 'Wait'),
      ('provider_disabled', 'available'),
      ('signup_disabled', 'closed'),
      ('user_banned', 'blocked'),
    ]) {
      expect(
        describeAuthError(AuthException('raw', code: code)),
        contains(text),
        reason: code,
      );
    }
  });

  test('never shows an internal error', () {
    expect(describeAuthError(StateError('secret')), isNot(contains('secret')));
    expect(describeAuthError(const AuthException('As told')), 'As told');
  });
}
