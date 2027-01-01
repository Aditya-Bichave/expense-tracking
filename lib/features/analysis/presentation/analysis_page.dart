import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/utils/currency_formatter.dart';
import 'package:expense_tracker/features/analysis/domain/analysis_data.dart';
import 'package:expense_tracker/features/analysis/domain/basic_analysis.dart';
import 'package:expense_tracker/features/analysis/domain/deep_analysis.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_cubit.dart';
import 'package:expense_tracker/features/analysis/presentation/basic_sections.dart';
import 'package:expense_tracker/features/analysis/presentation/deep_sections.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Charts of where the money goes: what happened for everyone, why and what
/// comes next with Pro.
class AnalysisPage extends StatefulWidget {
  const AnalysisPage({super.key});

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  bool _deep = false;

  /// Starts at the latest month that has something to show.
  late int _monthsBack;

  // Both keep what they worked out, so they live as long as their data.
  AnalysisData? _data;
  late DeepAnalysis _deepAnalysis;
  late BasicAnalysis _basicAnalysis;

  void _use(AnalysisData data) {
    if (_data == null) _monthsBack = data.monthsSinceLastEntry;
    final month = AnalysisData.addMonths(data.thisMonth, -_monthsBack);
    if (!identical(data, _data)) {
      _data = data;
      _deepAnalysis = DeepAnalysis(data);
      _basicAnalysis = BasicAnalysis(data, month);
    } else if (_basicAnalysis.month != month) {
      _basicAnalysis = BasicAnalysis(data, month);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AnalysisCubit>().state;
    final symbol = context.select<SettingsBloc, String>(
      (bloc) => bloc.state.currencySymbol,
    );
    final isDemo = context.select<SettingsBloc, bool>(
      (bloc) => bloc.state.isInDemoMode,
    );
    final isPro = context.select<SubscriptionCubit, bool>(
      (cubit) => cubit.state.isPro,
    );
    String money(double value) => CurrencyFormatter.format(value, symbol);

    final data = state.data;
    if (data != null) _use(data);
    return AppScaffold(
      appBar: AppBar(
        title: const Text('Analysis'),
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(RouteNames.dashboard),
        ),
      ),
      body: data == null
          ? Center(
              child: state.failed
                  ? OutlinedButton(
                      onPressed: context.read<AnalysisCubit>().load,
                      child: const Text('Couldn’t load. Try again'),
                    )
                  : const CircularProgressIndicator(),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: data.isEmpty
                    ? const _Empty()
                    : _sections(money, canSeeDeep: isPro || isDemo),
              ),
            ),
    );
  }

  Widget _sections(String Function(double) money, {required bool canSeeDeep}) {
    final sections = [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('Basic')),
          ButtonSegment(
            value: true,
            label: Text('Deep'),
            icon: Icon(Icons.auto_awesome_rounded),
          ),
        ],
        selected: {_deep},
        showSelectedIcon: false,
        onSelectionChanged: (value) => setState(() => _deep = value.first),
      ),
      if (!_deep) ...[
        _MonthPicker(
          month: _basicAnalysis.month,
          onEarlier: _monthsBack < AnalysisData.monthsBack - 1
              ? () => setState(() => _monthsBack++)
              : null,
          onLater: _monthsBack > 0 ? () => setState(() => _monthsBack--) : null,
        ),
        ...basicSections(context, _basicAnalysis, money),
        const _Reports(),
      ] else if (canSeeDeep)
        ...deepSections(context, _deepAnalysis, money)
      else
        const _ProTeaser(),
    ];
    return ListView.builder(
      // A new key starts at the top, with the animations of its own.
      key: ValueKey((_deep, _monthsBack)),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      itemCount: sections.length,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: sections[index],
      ),
    );
  }
}

class _MonthPicker extends StatelessWidget {
  const _MonthPicker({
    required this.month,
    required this.onEarlier,
    required this.onLater,
  });

  final DateTime month;
  final VoidCallback? onEarlier;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: 'Earlier month',
        onPressed: onEarlier,
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Text(
          DateFormat.yMMMM().format(month),
          textAlign: TextAlign.center,
          style: context.kit.typography.title,
        ),
      ),
      IconButton(
        tooltip: 'Later month',
        onPressed: onLater,
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.insights_rounded, size: 48),
        const SizedBox(height: 16),
        Text(
          'Add what you spend and earn, and the charts draw themselves.',
          textAlign: TextAlign.center,
          style: context.kit.typography.body,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.push(RouteNames.addExpenseWizard),
          child: const Text('Add an expense'),
        ),
      ],
    ),
  );
}

class _Reports extends StatelessWidget {
  const _Reports();

  static const _reports = [
    (
      'Spending by category',
      Icons.pie_chart_outline_rounded,
      RouteNames.reportSpendingCategory,
    ),
    (
      'Spending over time',
      Icons.show_chart_rounded,
      RouteNames.reportSpendingTime,
    ),
    (
      'Income and spending',
      Icons.compare_arrows_rounded,
      RouteNames.reportIncomeExpense,
    ),
    ('Budgets', Icons.savings_outlined, RouteNames.reportBudgetPerformance),
    ('Goals', Icons.flag_outlined, RouteNames.reportGoalProgress),
  ];

  @override
  Widget build(BuildContext context) => LiquidGlass(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          ListTile(
            title: Text(
              'Reports with filters',
              style: context.kit.typography.title,
            ),
          ),
          for (final (name, icon, route) in _reports)
            ListTile(
              leading: Icon(icon),
              title: Text(name),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('${RouteNames.dashboard}/$route'),
            ),
        ],
      ),
    ),
  );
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
          Text('See why, and what comes next', style: kit.typography.headline),
          const SizedBox(height: 12),
          for (final (icon, title) in deepAnalyses)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Icon(icon, size: 20, color: kit.colors.textPrimary),
                  const SizedBox(width: 12),
                  Expanded(child: Text(title, style: kit.typography.body)),
                ],
              ),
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
