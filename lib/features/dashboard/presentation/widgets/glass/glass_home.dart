import 'package:expense_tracker/core/auth/session_cubit.dart';
import 'package:expense_tracker/core/auth/session_state.dart';
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/features/dashboard/domain/entities/financial_overview.dart';
import 'package:expense_tracker/features/savings/domain/savings_engine.dart';
import 'package:expense_tracker/features/savings/presentation/bloc/savings_cubit.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/insight_card.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/money_orb.dart';
import 'package:expense_tracker/features/savings/presentation/widgets/quiet_week.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/features/transactions/presentation/widgets/transaction_list_item.dart';
import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// The Liquid Glass home: what is safe to spend today comes first, because
/// it is the one number that changes what someone does next.
class GlassHome extends StatelessWidget {
  const GlassHome({
    super.key,
    required this.overview,
    required this.onOpenTransaction,
    required this.onRefresh,
  });

  final FinancialOverview overview;
  final void Function(BuildContext, TransactionEntity) onOpenTransaction;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final symbol = context.select<SettingsBloc, String>(
      (bloc) => bloc.state.currencySymbol,
    );
    final savings = context.watch<SavingsCubit>().state;
    final snapshot = savings.snapshot;
    String money(double value) => CurrencyFormatter.format(value, symbol);
    final mustChooseBackup = context.select<CloudBackupCubit, bool>(
      (cubit) => cubit.state.status == CloudBackupStatus.choose,
    );

    final sections = <Widget>[
      _Greeting(streak: snapshot?.noSpendStreak ?? 0),
      if (mustChooseBackup) const BackupChoice(),
      _SafeToSpend(snapshot: snapshot, money: money),
      _Balance(overview: overview, money: money),
      const _QuickActions(),
      if (snapshot != null && snapshot.insights.isNotEmpty)
        InsightStrip(insights: snapshot.insights, money: money),
      const _AnalysisLink(),
      if (snapshot != null)
        QuietWeek(days: snapshot.lastSevenDays, goal: savings.quietGoal),
      if (overview.activeBudgetsSummary.isNotEmpty ||
          overview.activeGoalsSummary.isNotEmpty)
        _Plans(overview: overview, money: money),
      _Recent(
        items: snapshot?.recent ?? const [],
        symbol: symbol,
        onOpen: onOpenTransaction,
      ),
    ];

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        key: const ValueKey('glass_home'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (context, index) =>
            GlassEntrance(index: index, child: sections[index]),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.streak});

  final int streak;

  static String _hello(int hour) => switch (hour) {
    < 5 => 'Up late',
    < 12 => 'Good morning',
    < 17 => 'Good afternoon',
    _ => 'Good evening',
  };

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final session = context.watch<SessionCubit>().state;
    final name = session is SessionAuthenticated
        ? session.profile.fullName?.trim().split(' ').first
        : null;
    final hello = _hello(DateTime.now().hour);

    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              name == null || name.isEmpty ? hello : '$hello, $name',
              style: kit.typography.headline,
            ),
          ),
        ),
        if (streak > 0)
          Semantics(
            label: '$streak days in a row without spending',
            excludeSemantics: true,
            child: LiquidGlass(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              borderRadius: BorderRadius.circular(20),
              tint: context.glassAccent.glowB,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.local_fire_department_rounded, size: 18),
                  const SizedBox(width: 6),
                  Text('$streak', style: kit.typography.labelLarge),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _SafeToSpend extends StatelessWidget {
  const _SafeToSpend({required this.snapshot, required this.money});

  final SavingsSnapshot? snapshot;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final snapshot = this.snapshot;
    final safe = snapshot?.safeToday;
    final colors = Theme.of(context).colorScheme;
    final muted = kit.typography.body.copyWith(color: colors.onSurfaceVariant);

    if (snapshot != null && safe == null) {
      return LiquidGlass(
        onTap: () => context.push(
          '${RouteNames.transactionsList}/${RouteNames.addTransaction}',
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'What can you spend today?',
                    style: kit.typography.title,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Add your income and we’ll work it out after bills and goals.',
                    style: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            const MoneyOrb(level: 0.12, size: 84, semanticLabel: 'No plan yet'),
          ],
        ),
      );
    }

    final over = safe != null && safe < 0;
    final level = snapshot?.remainingShare ?? 0;
    final percent = (level * 100).round();
    return LiquidGlass(
      padding: const EdgeInsets.fromLTRB(22, 22, 18, 20),
      onTap: () => context.push(RouteNames.savingsLab),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over ? 'Over today by' : 'Safe to spend today',
                      style: muted,
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: CountUpText(
                        value: (safe ?? 0).abs(),
                        format: money,
                        style: kit.typography.display.copyWith(
                          fontSize: 46,
                          height: 1.1,
                          color: over ? colors.error : colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              MoneyOrb(
                level: level,
                size: 108,
                semanticLabel: '$percent percent of this month’s money left',
                child: Text(
                  '$percent%',
                  style: kit.typography.title.copyWith(
                    color: level > 0.5 ? colors.onPrimary : colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            snapshot == null
                ? 'Working it out…'
                : '${money(snapshot.safeThisMonth!)} left for '
                      '${snapshot.daysLeft} '
                      '${snapshot.daysLeft == 1 ? 'day' : 'days'}, '
                      'after ${money(snapshot.upcomingBills)} in bills and '
                      '${money(snapshot.goalReserve)} for goals.',
            style: muted,
          ),
        ],
      ),
    );
  }
}

class _Balance extends StatelessWidget {
  const _Balance({required this.overview, required this.money});

  final FinancialOverview overview;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    final month = DateFormat.MMM().format(DateTime.now());
    Widget figure(String label, double value, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: kit.typography.caption.copyWith(
              color: kit.colors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: CountUpText(
              value: value,
              format: money,
              style: kit.typography.bodyStrong.copyWith(
                fontSize: 17,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );

    return LiquidGlass(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        children: [
          figure('Balance', overview.overallBalance),
          const SizedBox(width: 12),
          figure(
            'In · $month',
            overview.totalIncome,
            color: kit.colors.success,
          ),
          const SizedBox(width: 12),
          figure('Out · $month', overview.totalExpenses),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    final accent = context.glassAccent;
    final actions = [
      (
        'Spend',
        Icons.bolt_rounded,
        null,
        () => context.push(RouteNames.addExpenseWizard),
      ),
      (
        'Split',
        Icons.call_split_rounded,
        accent.glowA,
        () => context.go(RouteNames.groups),
      ),
      (
        'Save',
        Icons.savings_rounded,
        accent.glowB,
        () =>
            context.push('${RouteNames.budgetsAndCats}/${RouteNames.addGoal}'),
      ),
      (
        'Lab',
        Icons.auto_awesome_rounded,
        null,
        () => context.push(RouteNames.savingsLab),
      ),
    ];

    return Row(
      children: [
        for (final (index, (label, icon, tint, onTap)) in actions.indexed) ...[
          if (index > 0) const SizedBox(width: 10),
          Expanded(
            child: LiquidGlass(
              padding: const EdgeInsets.symmetric(vertical: 14),
              borderRadius: BorderRadius.circular(22),
              tint: tint ?? Theme.of(context).colorScheme.primary,
              onTap: () {
                glassTick();
                onTap();
              },
              child: Column(
                children: [
                  Icon(icon, size: 24),
                  const SizedBox(height: 6),
                  Text(label, style: context.kit.typography.labelLarge),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Plans extends StatelessWidget {
  const _Plans({required this.overview, required this.money});

  final FinancialOverview overview;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final colors = context.kit.colors;
    return LiquidGlass(
      onTap: () => context.go(RouteNames.budgetsAndCats),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('On the go', style: context.kit.typography.title),
          for (final budget in overview.activeBudgetsSummary)
            _Meter(
              label: budget.budget.name,
              detail: budget.amountRemaining >= 0
                  ? '${money(budget.amountRemaining)} left'
                  : '${money(-budget.amountRemaining)} over',
              value: budget.percentageUsed,
              color: budget.percentageUsed > 1
                  ? colors.error
                  : context.glassAccent.glowA,
            ),
          for (final goal in overview.activeGoalsSummary)
            _Meter(
              label: goal.name,
              detail: '${money(goal.amountRemaining)} to go',
              value: goal.percentageComplete,
              color: colors.primary,
            ),
        ],
      ),
    );
  }
}

class _Meter extends StatelessWidget {
  const _Meter({
    required this.label,
    required this.detail,
    required this.value,
    required this.color,
  });

  final String label;
  final String detail;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: kit.typography.bodyStrong,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                detail,
                style: kit.typography.body.copyWith(
                  color: kit.colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
            duration: context.reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 1000),
            curve: Curves.easeOutCubic,
            builder: (context, shown, _) => LinearProgressIndicator(
              value: shown,
              color: color,
              semanticsLabel: '$label, $detail',
            ),
          ),
        ],
      ),
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent({
    required this.items,
    required this.symbol,
    required this.onOpen,
  });

  final List<TransactionEntity> items;
  final String symbol;
  final void Function(BuildContext, TransactionEntity) onOpen;

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return LiquidGlass(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 20, right: 8),
            child: Row(
              children: [
                Expanded(child: Text('Latest', style: kit.typography.title)),
                TextButton(
                  key: const ValueKey('button_recentTransactions_viewAll'),
                  onPressed: () => context.go(RouteNames.transactionsList),
                  child: const Text('See all'),
                ),
              ],
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Text(
                'Nothing here yet. Tap Spend to log your first one.',
                style: kit.typography.body.copyWith(
                  color: kit.colors.textSecondary,
                ),
              ),
            ),
          for (final item in items)
            TransactionListItem(
              transaction: item,
              currencySymbol: symbol,
              onTap: () => onOpen(context, item),
            ),
        ],
      ),
    );
  }
}

class _AnalysisLink extends StatelessWidget {
  const _AnalysisLink();

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;
    return LiquidGlass(
      onTap: () => context.push(RouteNames.analysis),
      child: Row(
        children: [
          Icon(Icons.insights_rounded, size: 32, color: kit.colors.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Analysis', style: kit.typography.title),
                Text(
                  'Where it goes, why, and what comes next',
                  style: kit.typography.caption,
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
    );
  }
}
