import 'dart:convert';

import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/subscription/domain/subscription.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseSubscriptionRepository implements SubscriptionRepository {
  SupabaseSubscriptionRepository(this._client, this._prefs);

  final SupabaseClient _client;
  final SharedPreferences _prefs;

  // Per user, so the next person to sign in on a device starts on Free.
  String get _cacheKey => 'subscription_v1_$userId';

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Subscription? cached() {
    final json = userId == null ? null : _prefs.getString(_cacheKey);
    if (json == null) return null;
    try {
      return Subscription.fromJson(jsonDecode(json) as Map<String, dynamic>);
    } catch (e) {
      log.warning('[Subscription] Ignoring an unreadable cache entry: $e');
      return null;
    }
  }

  @override
  Future<Subscription?> fetch() async {
    final id = userId;
    if (id == null) return null;
    final row = await _client
        .from('subscriptions')
        .select('status, provider, current_period_end, cancel_at_period_end')
        .eq('user_id', id)
        .maybeSingle();
    // The user may have signed out while this was on its way.
    if (userId != id) return null;
    if (row == null) {
      await _prefs.remove(_cacheKey);
      return null;
    }
    final subscription = Subscription.fromJson(row);
    await _prefs.setString(_cacheKey, jsonEncode(subscription.toJson()));
    return subscription;
  }

  @override
  Future<List<BillingPrice>> prices() async {
    final rows = await _client
        .from('billing_prices')
        .select('id, billing_interval, unit_amount, currency, trial_days')
        .eq('active', true)
        .order('unit_amount');
    return [for (final row in rows) BillingPrice.fromJson(row)];
  }

  @override
  Future<Uri> startCheckout(String priceId) =>
      _billingUrl({'action': 'checkout', 'price_id': priceId});

  @override
  Future<Uri> openPortal() => _billingUrl({'action': 'portal'});

  Future<Uri> _billingUrl(Map<String, String> body) async {
    try {
      final response = await _client.functions.invoke('billing', body: body);
      final url = Uri.parse((response.data as Map)['url'] as String);
      if (!url.isScheme('https')) throw const FormatException('Not https');
      return url;
    } on FunctionException catch (e) {
      final details = e.details;
      throw BillingException(
        details is Map && details['error'] is String && e.status < 500
            ? details['error'] as String
            : 'Billing isn’t available right now. Please try again.',
      );
    }
  }
}
