import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// What to tell the user about a failed sign-in.
///
/// The raw errors are written for developers. Wrong email and wrong password
/// share one message, so it does not reveal which addresses have an account.
String describeAuthError(Object error) {
  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException ||
      error is AuthRetryableFetchException) {
    return 'No connection. Check your internet and try again.';
  }
  if (error is! AuthException) {
    return 'Something went wrong. Please try again.';
  }
  return switch (error.code) {
    'invalid_credentials' => 'That email and password don’t match.',
    'email_not_confirmed' => 'Confirm your email first. We sent you a link.',
    'user_already_exists' ||
    'email_exists' => 'You already have an account. Try signing in.',
    'weak_password' => 'That password is too easy to guess. Try a longer one.',
    'same_password' => 'That’s already your password.',
    'otp_expired' => 'That code is wrong or has expired. Get a new one.',
    'over_email_send_rate_limit' ||
    'over_sms_send_rate_limit' ||
    'over_request_rate_limit' => 'Too many tries. Wait a minute and try again.',
    'provider_disabled' ||
    'email_provider_disabled' ||
    'phone_provider_disabled' => 'This way to sign in isn’t available yet.',
    'signup_disabled' => 'New accounts are closed right now.',
    'user_banned' => 'This account is blocked.',
    _ => error.message,
  };
}
