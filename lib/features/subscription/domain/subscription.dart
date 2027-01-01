import 'package:equatable/equatable.dart';

/// The user's paid plan as the billing provider last reported it.
class Subscription extends Equatable {
  const Subscription({
    required this.status,
    required this.provider,
    this.currentPeriodEnd,
    this.cancelAtPeriodEnd = false,
  });

  factory Subscription.fromJson(Map<String, dynamic> json) => Subscription(
    status: json['status'] as String,
    provider: json['provider'] as String,
    currentPeriodEnd: DateTime.tryParse(
      json['current_period_end'] as String? ?? '',
    ),
    cancelAtPeriodEnd: json['cancel_at_period_end'] as bool? ?? false,
  );

  final String status;
  final String provider;
  final DateTime? currentPeriodEnd;
  final bool cancelAtPeriodEnd;

  /// Kept the same as `isEntitled` in the edge functions. A failed renewal
  /// keeps access while the provider is still retrying the card.
  static const _entitled = {'trialing', 'active', 'past_due'};
  static const grace = Duration(days: 3);

  bool isProAt(DateTime now) =>
      _entitled.contains(status) &&
      currentPeriodEnd != null &&
      now.isBefore(currentPeriodEnd!.add(grace));

  Map<String, dynamic> toJson() => {
    'status': status,
    'provider': provider,
    'current_period_end': currentPeriodEnd?.toUtc().toIso8601String(),
    'cancel_at_period_end': cancelAtPeriodEnd,
  };

  @override
  List<Object?> get props => [
    status,
    provider,
    currentPeriodEnd,
    cancelAtPeriodEnd,
  ];
}

/// A price on sale. They live in the database, so changing one needs no
/// app release and the app never shows a price that is not charged.
class BillingPrice extends Equatable {
  const BillingPrice({
    required this.id,
    required this.isYearly,
    required this.unitAmount,
    required this.currency,
    required this.trialDays,
  });

  factory BillingPrice.fromJson(Map<String, dynamic> json) => BillingPrice(
    id: json['id'] as String,
    isYearly: json['billing_interval'] == 'year',
    unitAmount: json['unit_amount'] as int,
    currency: (json['currency'] as String).toUpperCase(),
    trialDays: json['trial_days'] as int? ?? 0,
  );

  final String id;
  final bool isYearly;

  /// In the currency's smallest unit, such as cents.
  final int unitAmount;
  final String currency;
  final int trialDays;

  static const _withoutMinorUnit = {'JPY', 'KRW', 'VND', 'CLP'};

  double get amount => _withoutMinorUnit.contains(currency)
      ? unitAmount + 0.0
      : unitAmount / 100;

  double get perMonth => isYearly ? amount / 12 : amount;

  @override
  List<Object?> get props => [id, isYearly, unitAmount, currency, trialDays];
}

abstract class SubscriptionRepository {
  /// The signed-in user's id, or null for a guest.
  String? get userId;

  /// The last known subscription, so paid features work offline.
  Subscription? cached();

  Future<Subscription?> fetch();
  Future<List<BillingPrice>> prices();

  /// Where to send the user to pay for [priceId].
  Future<Uri> startCheckout(String priceId);

  /// Where the user changes or cancels the plan.
  Future<Uri> openPortal();
}

/// A problem with a message meant for the user.
class BillingException implements Exception {
  const BillingException(this.message);
  final String message;
  @override
  String toString() => message;
}
