import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/aether_themes/presentation/widgets/financial_garden_widget.dart';
import 'package:expense_tracker/features/aether_themes/presentation/widgets/personal_constellation_widget.dart';
import 'package:expense_tracker/features/dashboard/domain/entities/financial_overview.dart';
import 'package:expense_tracker/features/dashboard/presentation/bloc/dashboard_bloc.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/dashboard_header.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/asset_distribution_section.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/recent_transactions_section.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/budget_summary_widget.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/goal_summary_widget.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/glass/glass_home.dart';
import 'package:expense_tracker/features/dashboard/presentation/widgets/stitch/stitch_dashboard_body.dart';
// Removed Expense/Income entity imports as they are handled by TransactionEntity
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/transactions/domain/entities/transaction_entity.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/ui_kit/theme/app_mode_theme.dart';
import 'package:expense_tracker/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/svg.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart'; // Import AppScaffold
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart'; // Import AppKitTheme
import 'package:expense_tracker/ui_bridge/bridge_circular_progress_indicator.dart';
import 'package:expense_tracker/ui_bridge/bridge_scaffold.dart';
import 'package:expense_tracker/ui_bridge/bridge_text_style.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  late DashboardBloc _dashboardBloc;

  @override
  void initState() {
    super.initState();
    log.info("[DashboardPage] initState called.");
    _dashboardBloc = BlocProvider.of<DashboardBloc>(context);
  }

  Future<void> _refreshDashboard() async {
    log.info("[DashboardPage] Pull-to-refresh triggered.");
    _dashboardBloc.add(const LoadDashboard(forceReload: true));

    try {
      // Wait for dashboard bloc to finish loading/erroring
      await _dashboardBloc.stream
          .firstWhere(
            (state) => state is DashboardLoaded || state is DashboardError,
          )
          .timeout(const Duration(seconds: 10));
      log.info("[DashboardPage] Refresh stream finished or timed out.");
    } catch (e) {
      log.warning(
        "[DashboardPage] Error or timeout waiting for refresh stream: $e",
      );
    }
  }

  void _navigateToDetailOrEdit(
    BuildContext context,
    TransactionEntity transaction,
  ) {
    log.info(
      "[DashboardPage] Navigate to Edit requested for TXN ID: ${transaction.id}",
    );
    const String routeName = RouteNames.editTransaction;
    final Map<String, String> params = {
      RouteNames.paramTransactionId: transaction.id,
    };
    context.pushNamed(routeName, pathParameters: params, extra: transaction);
  }

  Widget _buildElementalQuantumDashboard(
    BuildContext context,
    FinancialOverview overview,
    SettingsState settings,
  ) {
    final modeTheme = context.modeTheme;
    final kit = context.kit;

    return RefreshIndicator(
      onRefresh: _refreshDashboard,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding:
            modeTheme?.pagePadding.copyWith(top: 8, bottom: 80) ??
            EdgeInsets.only(top: kit.spacing.sm, bottom: 80.0),
        children: [
          DashboardHeader(overview: overview),
          SizedBox(height: kit.spacing.sm),
          AssetDistributionSection(accountBalances: overview.accountBalances),
          SizedBox(height: kit.spacing.lg),
          BudgetSummaryWidget(
            budgets: overview.activeBudgetsSummary,
            recentSpendingData:
                overview.recentSpendingSparkline, // Pass correct data
          ),
          SizedBox(height: kit.spacing.lg),
          GoalSummaryWidget(
            goals: overview.activeGoalsSummary,
            // Pass correct data to the correct parameter
            recentContributionData: overview.recentContributionSparkline,
          ),
          SizedBox(height: kit.spacing.lg),
          _buildReportNavigationButtons(context),
          SizedBox(height: kit.spacing.lg),
          RecentTransactionsSection(
            navigateToDetailOrEdit: _navigateToDetailOrEdit,
          ),
        ],
      ),
    );
  }

  Widget _buildAetherDashboardBody(
    BuildContext context,
    FinancialOverview overview,
    SettingsState settings,
  ) {
    final modeTheme = context.modeTheme;
    final kit = context.kit;
    final paletteId = settings.paletteIdentifier;
    Widget aetherContent = (paletteId == AppTheme.aetherPalette2)
        ? const FinancialGardenWidget()
        : const PersonalConstellationWidget();

    final String? bgPath = Theme.of(context).brightness == Brightness.dark
        ? modeTheme?.assets.mainBackgroundDark
        : modeTheme?.assets.mainBackgroundLight;

    return RefreshIndicator(
      onRefresh: _refreshDashboard,
      child: Stack(
        children: [
          if (bgPath != null && bgPath.isNotEmpty)
            Positioned.fill(child: SvgPicture.asset(bgPath, fit: BoxFit.cover)),
          ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding:
                modeTheme?.pagePadding.copyWith(
                  top: kToolbarHeight + MediaQuery.of(context).padding.top + 8,
                  bottom: 80,
                ) ??
                EdgeInsets.only(
                  top:
                      kToolbarHeight + MediaQuery.of(context).padding.top + 8.0,
                  bottom: 80.0,
                ),
            children: [
              Container(
                height: 300,
                alignment: Alignment.center,
                child: aetherContent,
              ),
              SizedBox(height: kit.spacing.lg),
              DashboardHeader(overview: overview),
              SizedBox(height: kit.spacing.lg),
              BudgetSummaryWidget(
                budgets: overview.activeBudgetsSummary,
                recentSpendingData:
                    overview.recentSpendingSparkline, // Pass correct data
              ),
              SizedBox(height: kit.spacing.lg),
              GoalSummaryWidget(
                goals: overview.activeGoalsSummary,
                recentContributionData:
                    overview.recentContributionSparkline, // Pass correct data
              ),
              SizedBox(height: kit.spacing.lg),
              _buildReportNavigationButtons(context),
              SizedBox(height: kit.spacing.lg),
              RecentTransactionsSection(
                navigateToDetailOrEdit: _navigateToDetailOrEdit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildReportNavigationButtons(BuildContext context) {
    // ... (implementation unchanged) ...
    final theme = Theme.of(
      context,
    ); // Maintaining Theme.of for legacy chips for now, can migrate to Bridge later
    final kit = context.kit;

    return Padding(
      padding: kit.spacing.hSm,
      child: Wrap(
        spacing: kit.spacing.sm,
        runSpacing: kit.spacing.xs,
        alignment: WrapAlignment.center,
        children: [
          ActionChip(
            key: const ValueKey('button_dashboard_to_spendingCategoryReport'),
            avatar: Icon(
              Icons.pie_chart_outline,
              size: 16,
              color: theme.colorScheme.secondary,
            ),
            label: Text('Spending / Cat', style: theme.textTheme.labelSmall),
            onPressed: () => context.push(
              '${RouteNames.dashboard}/${RouteNames.reportSpendingCategory}',
            ),
            visualDensity: VisualDensity.compact,
          ),
          ActionChip(
            key: const ValueKey('button_dashboard_to_spendingTimeReport'),
            avatar: Icon(
              Icons.timeline_outlined,
              size: 16,
              color: theme.colorScheme.secondary,
            ),
            label: Text('Spending / Time', style: theme.textTheme.labelSmall),
            onPressed: () => context.push(
              '${RouteNames.dashboard}/${RouteNames.reportSpendingTime}',
            ),
            visualDensity: VisualDensity.compact,
          ),
          ActionChip(
            key: const ValueKey('button_dashboard_to_incomeExpenseReport'),
            avatar: Icon(
              Icons.compare_arrows_outlined,
              size: 16,
              color: theme.colorScheme.secondary,
            ),
            label: Text(
              AppLocalizations.of(context)!.incomeVsExpense,
              style: theme.textTheme.labelSmall,
            ),
            onPressed: () => context.push(
              '${RouteNames.dashboard}/${RouteNames.reportIncomeExpense}',
            ),
            visualDensity: VisualDensity.compact,
          ),
          ActionChip(
            key: const ValueKey('button_dashboard_to_budgetPerformanceReport'),
            avatar: Icon(
              Icons.assignment_turned_in_outlined,
              size: 16,
              color: theme.colorScheme.secondary,
            ),
            label: Text('Budget Perf.', style: theme.textTheme.labelSmall),
            onPressed: () => context.push(
              '${RouteNames.dashboard}/${RouteNames.reportBudgetPerformance}',
            ),
            visualDensity: VisualDensity.compact,
          ),
          ActionChip(
            key: const ValueKey('button_dashboard_to_goalProgressReport'),
            avatar: Icon(
              Icons.track_changes_outlined,
              size: 16,
              color: theme.colorScheme.secondary,
            ),
            label: Text('Goal Progress', style: theme.textTheme.labelSmall),
            onPressed: () => context.push(
              '${RouteNames.dashboard}/${RouteNames.reportGoalProgress}',
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    log.info("[DashboardPage] Build method called.");
    final settingsState = context.watch<SettingsBloc>().state;
    final uiMode = settingsState.uiMode;
    final isAether = uiMode == UIMode.aether;
    final kit = context.kit;

    if (uiMode == UIMode.glass) {
      return AppScaffold(
        // The content runs on under the floating navigation bar.
        safeAreaBottom: false,
        body: _buildBody(context, uiMode, settingsState),
      );
    }

    return AppScaffold(
      // Aether draws its background behind the app bar, which AppScaffold does
      // not support.
      body: isAether
          ? BridgeScaffold(
              extendBodyBehindAppBar: true,
              appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
              body: _buildBody(context, uiMode, settingsState),
            )
          : AppScaffold(
              appBar: AppBar(
                title: Text("Dashboard", style: kit.typography.title),
              ),
              body: _buildBody(context, uiMode, settingsState),
              safeAreaTop: true, // Default
            ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    UIMode uiMode,
    SettingsState settingsState,
  ) {
    final theme = Theme.of(context);

    return BlocConsumer<DashboardBloc, DashboardState>(
      listener: (context, state) {
        if (state is DashboardError) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text("Dashboard Error: ${state.message}"),
                backgroundColor: theme.colorScheme.error,
              ),
            );
        }
      },
      builder: (context, state) {
        log.fine(
          "[DashboardPage] BlocBuilder building for state: ${state.runtimeType}",
        );
        Widget bodyContent;

        if (state is DashboardLoading && !state.isReloading) {
          bodyContent = const Center(child: BridgeCircularProgressIndicator());
        } else if (state is DashboardLoaded ||
            (state is DashboardLoading && state.isReloading)) {
          final overview = state is DashboardLoaded
              ? state.overview
              : (state as DashboardLoading).previous;
          if (overview == null && state is DashboardLoading) {
            bodyContent = const Center(
              child: BridgeCircularProgressIndicator(),
            ); // Still loading initial data
          } else if (overview == null) {
            bodyContent = const Center(
              child: Text("Failed to load overview data."),
            ); // Error case if overview somehow null after loading
          } else {
            switch (uiMode) {
              case UIMode.aether:
                bodyContent = _buildAetherDashboardBody(
                  context,
                  overview,
                  settingsState,
                );
                break;
              case UIMode.glass:
                bodyContent = GlassHome(
                  overview: overview,
                  onOpenTransaction: _navigateToDetailOrEdit,
                  onRefresh: _refreshDashboard,
                );
                break;
              case UIMode.stitch:
                bodyContent = StitchDashboardBody(
                  overview: overview,
                  navigateToDetailOrEdit: _navigateToDetailOrEdit,
                  onRefresh: _refreshDashboard,
                );
                break;
              case UIMode.quantum:
              case UIMode.elemental:
                bodyContent = _buildElementalQuantumDashboard(
                  context,
                  overview,
                  settingsState,
                );
                break;
            }
          }
        } else if (state is DashboardError) {
          bodyContent = Center(
            child: Padding(
              padding: context.space.allXl,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Error loading dashboard: ${state.message}',
                    style: BridgeTextStyle(color: theme.colorScheme.error),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    key: const ValueKey('button_dashboard_retry'),
                    onPressed: _refreshDashboard,
                    icon: const Icon(Icons.refresh),
                    label: const Text("Retry"),
                  ),
                ],
              ),
            ),
          );
        } else {
          // Initial state
          bodyContent = const Center(child: BridgeCircularProgressIndicator());
        }

        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: KeyedSubtree(
            // A reload keeps the page, its scroll position included.
            key: ValueKey(
              '${state is DashboardLoading && state.isReloading ? DashboardLoaded : state.runtimeType}$uiMode',
            ),
            child: bodyContent,
          ),
        );
      },
    );
  }
}
