import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/subscription/domain/subscription.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class SubscriptionState extends Equatable {
  const SubscriptionState({
    this.isPro = false,
    this.isSignedIn = false,
    this.subscription,
    this.prices,
    this.pricesFailed = false,
    this.isOpening = false,
    this.error,
  });

  final bool isPro;
  final bool isSignedIn;
  final Subscription? subscription;

  /// Null while loading.
  final List<BillingPrice>? prices;
  final bool pricesFailed;

  /// A checkout or portal page is being prepared.
  final bool isOpening;
  final String? error;

  @override
  List<Object?> get props => [
    isPro,
    isSignedIn,
    subscription,
    prices,
    pricesFailed,
    isOpening,
    error,
  ];
}

class SubscriptionCubit extends Cubit<SubscriptionState> {
  SubscriptionCubit(
    this._repository, {
    Stream<void>? authChanges,
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       super(const SubscriptionState()) {
    _authSubscription = authChanges?.listen(
      (_) => unawaited(refresh()),
      onError: (Object e) => log.warning('[Subscription] Auth stream: $e'),
    );
  }

  final SubscriptionRepository _repository;
  final DateTime Function() _now;
  StreamSubscription<void>? _authSubscription;

  void _emit({
    Subscription? Function()? subscription,
    List<BillingPrice>? prices,
    bool? pricesFailed,
    bool isOpening = false,
    String? error,
  }) {
    if (isClosed) return;
    final current = subscription == null ? state.subscription : subscription();
    emit(
      SubscriptionState(
        isPro: current?.isProAt(_now()) ?? false,
        isSignedIn: _repository.userId != null,
        subscription: current,
        prices: prices ?? state.prices,
        pricesFailed: pricesFailed ?? state.pricesFailed,
        isOpening: isOpening,
        error: error,
      ),
    );
  }

  Future<void> refresh() async {
    _emit(subscription: _repository.cached);
    try {
      final latest = await _repository.fetch();
      _emit(subscription: () => latest);
    } catch (e) {
      // Offline: what was last known still holds until it runs out.
      log.warning('[Subscription] Refresh failed: $e');
    }
  }

  Future<void> loadPrices() async {
    try {
      _emit(prices: await _repository.prices(), pricesFailed: false);
    } catch (e) {
      log.warning('[Subscription] Loading prices failed: $e');
      _emit(pricesFailed: true);
    }
  }

  /// The provider confirms a payment to our server, not to the app, and that
  /// can take a few seconds longer than the way back from the checkout page.
  Future<void> waitForPro({
    int attempts = 6,
    Duration interval = const Duration(seconds: 2),
  }) async {
    for (var i = 0; i < attempts && !state.isPro && !isClosed; i++) {
      if (i > 0) await Future<void>.delayed(interval);
      await refresh();
    }
  }

  Future<Uri?> checkout(String priceId) =>
      _open(() => _repository.startCheckout(priceId));

  Future<Uri?> portal() => _open(_repository.openPortal);

  Future<Uri?> _open(Future<Uri> Function() request) async {
    if (state.isOpening) return null;
    _emit(isOpening: true);
    try {
      final url = await request();
      _emit();
      return url;
    } on BillingException catch (e) {
      _emit(error: e.message);
    } catch (e, s) {
      log.warning('[Subscription] Opening billing failed: $e\n$s');
      _emit(error: 'Couldn’t reach billing. Check your connection.');
    }
    return null;
  }

  @override
  Future<void> close() {
    _authSubscription?.cancel();
    return super.close();
  }
}
