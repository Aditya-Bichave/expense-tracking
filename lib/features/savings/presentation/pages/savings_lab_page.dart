import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/insight_card.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/money_orb.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Everything the savings engine knows, with the paid tools below the free.
class SavingsLabPage extends StatelessWidget {
  const SavingsLabPage({super.key});

  @override
  Widget build(BuildContext context) {
    final symbol = context.select<SettingsBloc, String>(
      (bloc) => bloc.state.currencySymbol,
    );
    final state = context.watch<SavingsCubit>().state;
    final isPro = context.select<SubscriptionCubit, bool>(
      (cubit) => cubit.state.isPro,
    );
    // Demo data is there to show the app off, the paid parts included.
    final isDemo = context.select<SettingsBloc, bool>(
      (bloc) => bloc.state.isInDemoMode,
    );
    String money(double value) => CurrencyFormatter.format(value, symbol);

    final snapshot = state.snapshot;
    return AppScaffold(
      appBar: AppBar(
        title: const Text('Savings Lab'),
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(RouteNames.dashboard),
        ),
      ),
      body: snapshot == null
          ? Center(
              child: state.failed
                  ? OutlinedButton(
                      onPressed: context.read<SavingsCubit>().load,
                      child: const Text('Couldn’t load. Try again'),
                    )
                  : const CircularProgressIndicator(),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                  children: [
                    for (final (index, section) in [
                      _Score(score: snapshot.score),
                      if (snapshot.insights.isNotEmpty)
                        InsightStrip(insights: snapshot.insights, money: money),
                      if (isPro || isDemo) ...[
                        _Forecast(snapshot: snapshot, money: money),
                        _Subscriptions(
                          items: snapshot.subscriptions,
                          money: money,
                        ),
                        WhatIfPlanner(
                          categories: snapshot.categories,
                          money: money,
                        ),
                      ] else
                        const _ProTeaser(),
                    ].indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: GlassEntrance(index: index, child: section),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score({required this.score});

  final int? score;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final score = this.score;
    return LiquidGlass(
      child: Row(
        children: [
          MoneyOrb(
            level: (score ?? 0) / 100,
            size: 104,
            semanticLabel: score == null
                ? 'No savings score yet'
                : 'Savings score $score out of 100',
            child: Text(
              score?.toString() ?? '–',
              style: kit.typography.headline.copyWith(
                color: (score ?? 0) > 50
                    ? kit.colors.onPrimary
                    : kit.colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Savings score', style: kit.typography.title),
                const SizedBox(height: 6),
                Text(
                  score == null
                      ? 'Log some income and spending to get a score.'
                      : 'From how much you keep, your cushion, your trend and '
                            'your no-spend days.',
                  style: kit.typography.body.copyWith(
                    color: kit.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Forecast extends StatelessWidget {
  const _Forecast({required this.snapshot, required this.money});

  final SavingsSnapshot snapshot;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final income = snapshot.expectedIncome;
    final left = income == null ? null : income - snapshot.forecastSpend;
    return LiquidGlass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('By month end', style: kit.typography.title),
          const SizedBox(height: 8),
          CountUpText(
            value: snapshot.forecastSpend,
            format: money,
            style: kit.typography.display,
          ),
          const SizedBox(height: 4),
          Text(
            left == null
                ? 'Spent, at your current pace and with bills due.'
                : left >= 0
                ? 'Spent at your current pace, leaving ${money(left)}.'
                : 'Spent at your current pace. That’s ${money(-left)} more '
                      'than comes in.',
            style: kit.typography.body.copyWith(
              color: kit.colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _Subscriptions extends StatelessWidget {
  const _Subscriptions({required this.items, required this.money});

  final List<DetectedSubscription> items;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final muted = kit.typography.body.copyWith(color: kit.colors.textSecondary);
    final total = items.fold<double>(0, (sum, s) => sum + s.yearlyCost);

    return LiquidGlass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Charges on repeat', style: kit.typography.title),
          const SizedBox(height: 4),
          Text(
            items.isEmpty
                ? 'None found. We look for the same charge at a regular gap.'
                : '${money(total)} a year. Still using all of them?',
            style: muted,
          ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.title, style: kit.typography.bodyStrong),
                        Text(
                          'Next around '
                          '${DateFormat.MMMd().format(item.nextExpected)}',
                          style: muted,
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(item.amount),
                        style: kit.typography.bodyStrong,
                      ),
                      Text(switch (item.cadenceDays) {
                        7 => 'weekly',
                        30 => 'monthly',
                        _ => 'yearly',
                      }, style: muted),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Drag a category down and see what a year of that is worth.
class WhatIfPlanner extends StatefulWidget {
  const WhatIfPlanner({
    super.key,
    required this.categories,
    required this.money,
  });

  final List<CategorySpend> categories;
  final String Function(double) money;

  @override
  State<WhatIfPlanner> createState() => _WhatIfPlannerState();
}

class _WhatIfPlannerState extends State<WhatIfPlanner> {
  final _cuts = <String, double>{};

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final categories = widget.categories
        .where((c) => c.monthlyAverage > 0)
        .take(5)
        .toList();
    final saved = categories.fold<double>(
      0,
      (sum, c) => sum + c.yearlySavingIfCutBy(_cuts[c.id] ?? 0),
    );

    return LiquidGlass(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What if you cut back?', style: kit.typography.title),
          const SizedBox(height: 4),
          if (categories.isEmpty)
            Text(
              'This needs one full month of spending to plan with.',
              style: kit.typography.body.copyWith(
                color: kit.colors.textSecondary,
              ),
            )
          else ...[
            Text(
              '${widget.money(saved)} a year back in your pocket',
              key: const ValueKey('what_if_total'),
              style: kit.typography.headline.copyWith(
                color: kit.colors.primary,
              ),
            ),
            const SizedBox(height: 8),
            for (final category in categories) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${category.name}, '
                      '${widget.money(category.monthlyAverage)} a month',
                      style: kit.typography.body,
                    ),
                  ),
                  Text(
                    '−${(_cuts[category.id] ?? 0).round()}%',
                    style: kit.typography.bodyStrong,
                  ),
                ],
              ),
              Slider(
                value: _cuts[category.id] ?? 0,
                max: 50,
                divisions: 10,
                label: '−${(_cuts[category.id] ?? 0).round()}%',
                semanticFormatterCallback: (value) =>
                    '${category.name}, ${value.round()} percent less',
                onChanged: (value) =>
                    setState(() => _cuts[category.id] = value),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ProTeaser extends StatelessWidget {
  const _ProTeaser();

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return LiquidGlass(
      tint: kit.colors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 28),
          const SizedBox(height: 12),
          Text('Go deeper with Pro', style: kit.typography.headline),
          const SizedBox(height: 6),
          Text(
            'Find forgotten subscriptions, see where the month will end, and '
            'plan what cutting back is worth.',
            style: kit.typography.body,
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => context.push(RouteNames.upgrade),
            child: const Text('See Pro'),
          ),
        ],
      ),
    );
  }
}
