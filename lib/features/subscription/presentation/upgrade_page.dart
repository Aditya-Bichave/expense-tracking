import 'dart:async';

import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/subscription/domain/subscription.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/foundation.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

/// Apple and Google require their own payment systems for digital goods in
/// phone apps, so this checkout is offered on the web only.
bool get canBuyHere => kIsWeb;

class UpgradePage extends StatefulWidget {
  const UpgradePage({
    super.key,
    this.returnedFromCheckout = false,
    this.canBuy,
  });

  final bool returnedFromCheckout;
  final bool? canBuy;

  @override
  State<UpgradePage> createState() => _UpgradePageState();
}

class _UpgradePageState extends State<UpgradePage> {
  bool _yearly = true;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<SubscriptionCubit>();
    unawaited(cubit.loadPrices());
    unawaited(
      widget.returnedFromCheckout ? cubit.waitForPro() : cubit.refresh(),
    );
  }

  Future<void> _go(Future<Uri?> Function() request) async {
    final url = await request();
    if (url == null) return;
    var opened = false;
    try {
      opened = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
    } catch (e, s) {
      log.warning('Failed to open the billing page: $e\n$s');
    }
    if (!opened && mounted) {
      AppToast.show(
        context,
        'Couldn’t open the billing page.',
        type: AppToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final muted = kit.typography.body.copyWith(color: kit.colors.textSecondary);

    return AppScaffold(
      appBar: AppBar(
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(RouteNames.dashboard),
        ),
      ),
      body: BlocConsumer<SubscriptionCubit, SubscriptionState>(
        listenWhen: (before, after) =>
            after.error != null && before.error != after.error,
        listener: (context, state) =>
            AppToast.show(context, state.error!, type: AppToastType.error),
        builder: (context, state) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              children: [
                GlassEntrance(
                  child: Text(
                    state.isPro
                        ? 'You’re on Pro'
                        : 'Find the money you’re leaking',
                    style: kit.typography.display,
                  ),
                ),
                const SizedBox(height: 8),
                GlassEntrance(
                  index: 1,
                  child: Text(
                    state.isPro
                        ? _renewal(state.subscription!)
                        : 'Tracking is free, always. Pro shows you where to '
                              'save.',
                    style: muted,
                  ),
                ),
                const SizedBox(height: 20),
                const GlassEntrance(index: 2, child: _Comparison()),
                const SizedBox(height: 20),
                GlassEntrance(index: 3, child: _action(context, state, muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _renewal(Subscription subscription) {
    final end = subscription.currentPeriodEnd;
    if (end == null) return '';
    final date = DateFormat.yMMMMd().format(end.toLocal());
    if (subscription.status == 'past_due') {
      return 'Your last payment failed. Update your card to keep Pro.';
    }
    return subscription.cancelAtPeriodEnd ? 'Ends $date' : 'Renews $date';
  }

  Widget _action(
    BuildContext context,
    SubscriptionState state,
    TextStyle muted,
  ) {
    final cubit = context.read<SubscriptionCubit>();
    final canBuy = widget.canBuy ?? canBuyHere;
    Widget note(String text) =>
        Text(text, style: muted, textAlign: TextAlign.center);

    if (state.isPro) {
      if (!canBuy) return note('Manage your plan on the web.');
      return FilledButton(
        onPressed: state.isOpening ? null : () => _go(cubit.portal),
        child: const Text('Manage plan'),
      );
    }
    if (widget.returnedFromCheckout) {
      return Column(
        children: [
          note(
            'Your payment is being confirmed. This can take a minute, and '
            'you don’t need to pay again.',
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => unawaited(cubit.waitForPro()),
            child: const Text('Check again'),
          ),
        ],
      );
    }
    if (!canBuy) {
      return note('Pro can’t be bought in the mobile app yet.');
    }

    final prices = state.prices;
    if (state.pricesFailed || (prices != null && prices.isEmpty)) {
      return Column(
        children: [
          note('Plans aren’t available right now.'),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => unawaited(cubit.loadPrices()),
            child: const Text('Try again'),
          ),
        ],
      );
    }
    if (prices == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final monthly = prices.where((p) => !p.isYearly).firstOrNull;
    final yearly = prices.where((p) => p.isYearly).firstOrNull;
    final chosen = (_yearly ? yearly ?? monthly : monthly ?? yearly)!;
    // The server gives one trial per account.
    final trialDays = state.subscription == null ? chosen.trialDays : 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final price in [?yearly, ?monthly])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _PriceOption(
              price: price,
              monthly: monthly,
              selected: price == chosen,
              onTap: () => setState(() => _yearly = price.isYearly),
            ),
          ),
        const SizedBox(height: 4),
        FilledButton(
          key: const ValueKey('upgrade_buy'),
          onPressed: state.isOpening
              ? null
              : state.isSignedIn
              ? () => _go(() => cubit.checkout(chosen.id))
              : () => context.go(RouteNames.login),
          child: Text(
            !state.isSignedIn
                ? 'Sign in to get Pro'
                : trialDays > 0
                ? 'Start $trialDays-day free trial'
                : 'Get Pro',
          ),
        ),
        const SizedBox(height: 12),
        note(
          trialDays > 0
              ? 'Then ${_format(chosen)} a ${chosen.isYearly ? 'year' : 'month'}. '
                    'Cancel any time before the trial ends.'
              : 'Renews until you cancel. Cancel any time.',
        ),
      ],
    );
  }
}

String _format(BillingPrice price, [double? amount]) =>
    NumberFormat.simpleCurrency(
      name: price.currency,
    ).format(amount ?? price.amount);

class _PriceOption extends StatelessWidget {
  const _PriceOption({
    required this.price,
    required this.monthly,
    required this.selected,
    required this.onTap,
  });

  final BillingPrice price;
  final BillingPrice? monthly;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final monthly = this.monthly;
    final saving =
        price.isYearly &&
            monthly != null &&
            monthly.currency == price.currency &&
            monthly.amount > 0
        ? ((1 - price.perMonth / monthly.amount) * 100).round()
        : 0;

    return Semantics(
      selected: selected,
      child: LiquidGlass(
        tint: selected ? kit.colors.primary : null,
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: kit.colors.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    price.isYearly ? 'Yearly' : 'Monthly',
                    style: kit.typography.title,
                  ),
                  if (saving > 0)
                    Text('Save $saving%', style: kit.typography.body),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(_format(price), style: kit.typography.title),
                Text(
                  price.isYearly
                      ? '${_format(price, price.perMonth)} a month'
                      : 'a month',
                  style: kit.typography.caption,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison();

  static const _rows = [
    ('Spending, income, budgets and goals', true),
    ('Groups and splitting', true),
    ('Safe to spend and no-spend challenge', true),
    ('8 basic analyses', true),
    ('12 deep analyses', false),
    ('Hidden subscription finder', false),
    ('Month-end forecast', false),
    ('What-if savings planner', false),
  ];

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    Widget mark(bool included) => SizedBox(
      width: 52,
      child: Icon(
        included ? Icons.check_rounded : Icons.remove_rounded,
        size: 22,
        semanticLabel: included ? 'Included' : 'Not included',
        color: included ? kit.colors.primary : kit.colors.textMuted,
      ),
    );
    Widget heading(String text) => SizedBox(
      width: 52,
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: kit.typography.labelLarge,
      ),
    );

    return LiquidGlass(
      child: Column(
        children: [
          Row(children: [const Spacer(), heading('Free'), heading('Pro')]),
          for (final (label, free) in _rows)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Row(
                children: [
                  Expanded(child: Text(label, style: kit.typography.body)),
                  mark(free),
                  mark(true),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
