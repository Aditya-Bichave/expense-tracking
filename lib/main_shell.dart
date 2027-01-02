import 'package:expense_tracker/features/transactions/presentation/bloc/transaction_list_bloc.dart';
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/utils/e2e_ready.dart';
import 'package:expense_tracker/core/widgets/demo_indicator_widget.dart'; // Import Demo Indicator
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:flutter_bloc/flutter_bloc.dart'; // Import bloc
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart'; // Import SettingsBloc
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/glass/aurora_background.dart';
import 'package:expense_tracker/ui_kit/glass/glass_navigation.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';

class MainShell extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({super.key, required this.navigationShell});

  // Function to handle tapping on the BottomNavigationBar items
  void _onTap(BuildContext context, int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  // Helper to get the icon for each tab index
  IconData _getIconForIndex(int index, bool isActive) {
    switch (index) {
      case 0: // Dashboard
        return isActive ? Icons.dashboard_rounded : Icons.dashboard_outlined;
      case 1: // Transactions
        return isActive
            ? Icons.receipt_long_rounded
            : Icons.receipt_long_outlined;
      case 2: // Groups
        return isActive ? Icons.group_rounded : Icons.group_outlined;
      case 3: // Plan (Budgets/Goals)
        return isActive ? Icons.savings_rounded : Icons.savings_outlined;
      case 4: // Accounts
        return isActive
            ? Icons.account_balance_wallet_rounded
            : Icons.account_balance_wallet_outlined;
      case 5: // Recurring
        return isActive ? Icons.autorenew_rounded : Icons.autorenew_outlined;
      case 6: // Settings
        return isActive ? Icons.settings_rounded : Icons.settings_outlined;
      default:
        return Icons.help_outline; // Fallback
    }
  }

  // Helper to get the label for each tab index
  String _getLabelForIndex(int index) {
    switch (index) {
      case 0:
        return 'Dashboard';
      case 1:
        return 'Transactions';
      case 2:
        return 'Groups';
      case 3:
        return 'Plan';
      case 4:
        return 'Accounts';
      case 5:
        return 'Recurring';
      case 6:
        return 'Settings';
      default:
        return '';
    }
  }

  // Helper to get FAB tooltip based on tab index
  String _getFabTooltip(int index) {
    switch (index) {
      case 0: // Dashboard
      case 1: // Transactions
        return 'Add Transaction';
      case 4: // Accounts
        return 'Add Account';
      case 5: // Recurring
        return 'Add Recurring Transaction';
      default:
        return 'Add';
    }
  }

  /// Adds whatever the open tab is about.
  void _add(BuildContext context, int tabIndex) {
    final target = switch (tabIndex) {
      0 => RouteNames.addExpenseWizard,
      4 => '${RouteNames.accounts}/${RouteNames.addAccount}',
      5 => '${RouteNames.recurring}/${RouteNames.addRecurring}',
      _ => '${RouteNames.transactionsList}/${RouteNames.addTransaction}',
    };
    log.info('[MainShell] Add from tab $tabIndex: $target');
    context.push(target);
  }

  // The rest is one tap away under "More",
  // because seven tabs on a phone leave each too small to hit.
  static const _barTabs = [0, 1, 3];
  static const _moreTabs = [2, 4, 5, 6];

  GlassDestination _destination(int index) => GlassDestination(
    label: switch (index) {
      0 => 'Home',
      1 => 'Activity', // short enough for a narrow phone
      _ => _getLabelForIndex(index),
    },
    icon: _getIconForIndex(index, false),
    activeIcon: _getIconForIndex(index, true),
  );

  Widget _buildGlassShell(BuildContext context, int current) {
    final isWide = MediaQuery.sizeOf(context).width >= 900;
    final addTooltip = switch (current) {
      4 || 5 => _getFabTooltip(current),
      _ => 'Add Transaction',
    };
    final content = Column(
      children: [
        const SafeArea(bottom: false, child: DemoIndicatorWidget()),
        // A page hides what was painted before it from screen readers. This
        // keeps that inside the page, so that the demo can still be left.
        Expanded(child: Semantics(container: true, child: navigationShell)),
      ],
    );

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            GlassNavRail(
              destinations: [for (var i = 0; i < 7; i++) _destination(i)],
              selectedIndex: current,
              onSelected: (index) => _onTap(context, index),
              onAdd: () => _add(context, current),
              addTooltip: addTooltip,
            ),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: content,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final inBar = _barTabs.indexOf(current);
    return Scaffold(
      extendBody: true,
      // Pages reach behind the bar. Floating buttons go by the view padding,
      // and without this they would be behind the bar, too.
      body: Builder(
        builder: (context) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              viewPadding: media.viewPadding.copyWith(
                bottom: media.padding.bottom,
              ),
            ),
            child: content,
          );
        },
      ),
      bottomNavigationBar: GlassNavBar(
        destinations: [
          for (final index in _barTabs) _destination(index),
          const GlassDestination(
            label: 'More',
            icon: Icons.grid_view_outlined,
            activeIcon: Icons.grid_view_rounded,
          ),
        ],
        selectedIndex: inBar >= 0 ? inBar : 3,
        onSelected: (slot) => slot == 3
            ? _showMore(context, current)
            : _onTap(context, _barTabs[slot]),
        onAdd: () => _add(context, current),
        addTooltip: addTooltip,
      ),
    );
  }

  Future<void> _showMore(BuildContext context, int current) async {
    final chosen = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final index in _moreTabs)
                ListTile(
                  leading: Icon(_getIconForIndex(index, index == current)),
                  title: Text(_getLabelForIndex(index)),
                  selected: index == current,
                  onTap: () => Navigator.pop(sheet, index),
                ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.insights_rounded),
                title: const Text('Analysis'),
                onTap: () => Navigator.pop(sheet, RouteNames.analysis),
              ),
              ListTile(
                leading: const Icon(Icons.auto_awesome_rounded),
                title: const Text('Savings Lab'),
                onTap: () => Navigator.pop(sheet, RouteNames.savingsLab),
              ),
              ListTile(
                leading: const Icon(Icons.workspace_premium_rounded),
                title: const Text('Pro'),
                onTap: () => Navigator.pop(sheet, RouteNames.upgrade),
              ),
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    if (chosen is int) _onTap(context, chosen);
    if (chosen is String) context.push(chosen);
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      signalE2EReady();
    });

    final theme = Theme.of(context);
    final kit = context.kit;
    final navTheme = theme.bottomNavigationBarTheme;
    final currentTabIndex = navigationShell.currentIndex;
    // --- Check Demo Mode State ---
    // Trigger rebuild when demo mode changes
    context.watch<SettingsBloc>().state.isInDemoMode;
    // --- End Check ---

    if (context.isGlassMode) return _buildGlassShell(context, currentTabIndex);

    // Accounts and recurring entries have a button of their own in the same
    // place, and so do transactions while several are being selected.
    final bool showFab =
        currentTabIndex == 0 ||
        currentTabIndex == 1 &&
            !context.select<TransactionListBloc, bool>(
              (bloc) => bloc.state.isInBatchEditMode,
            );

    return AppScaffold(
      // --- Wrap body with DemoIndicatorWidget ---
      body: Stack(
        children: [
          // Main Content
          navigationShell,
          // Demo Indicator Overlay
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: DemoIndicatorWidget(),
          ),
        ],
      ),
      // --- End Wrap ---
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: currentTabIndex,
        onTap: (index) => _onTap(context, index),
        type: navTheme.type ?? BottomNavigationBarType.fixed,
        backgroundColor: kit.colors.surface, // Use token
        selectedItemColor: navTheme.selectedItemColor ?? kit.colors.primary,
        unselectedItemColor:
            navTheme.unselectedItemColor ?? kit.colors.textSecondary,
        selectedLabelStyle: navTheme.selectedLabelStyle,
        unselectedLabelStyle: navTheme.unselectedLabelStyle,
        selectedIconTheme: navTheme.selectedIconTheme,
        unselectedIconTheme: navTheme.unselectedIconTheme,
        showSelectedLabels: navTheme.showSelectedLabels ?? true,
        showUnselectedLabels: navTheme.showUnselectedLabels ?? true,
        elevation: navTheme.elevation ?? 8.0,
        items: List.generate(7, (index) {
          return BottomNavigationBarItem(
            icon: Icon(_getIconForIndex(index, false)),
            activeIcon: Icon(_getIconForIndex(index, true)),
            label: _getLabelForIndex(index),
          );
        }),
      ),
      floatingActionButton: showFab
          ? FloatingActionButton(
              heroTag: 'main_shell_fab',
              onPressed: () => _add(context, currentTabIndex),
              tooltip: _getFabTooltip(currentTabIndex),
              child: const Icon(Icons.add),
            )
          : null,
      // floatingActionButtonLocation: FloatingActionButtonLocation.endFloat, // AppScaffold default
    );
  }
}
