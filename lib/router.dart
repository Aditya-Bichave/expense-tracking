import 'package:expense_tracker/features/analysis/presentation/analysis_cubit.dart';
import 'package:expense_tracker/features/analysis/presentation/analysis_page.dart'
    deferred as analysis;
import 'dart:async';

import 'package:expense_tracker/core/auth/session_cubit.dart';
import 'package:expense_tracker/core/auth/session_state.dart';
import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/screens/initial_setup_screen.dart';
import 'package:expense_tracker/features/accounts/presentation/pages/accounts_tab_page.dart';
import 'package:expense_tracker/features/accounts/presentation/pages/add_edit_account_page.dart';
import 'package:expense_tracker/features/add_expense/presentation/pages/add_expense_wizard_page.dart'
    deferred as wizard;
import 'package:expense_tracker/features/auth/presentation/pages/e2e_bypass_page.dart';
import 'package:expense_tracker/features/auth/presentation/pages/lock_screen.dart';
import 'package:expense_tracker/features/auth/presentation/pages/login_page.dart';
import 'package:expense_tracker/features/auth/presentation/pages/new_password_page.dart';
import 'package:expense_tracker/features/auth/presentation/pages/verify_otp_page.dart';
import 'package:expense_tracker/features/budgets/presentation/pages/add_edit_budget_page.dart';
import 'package:expense_tracker/features/budgets/presentation/pages/budget_detail_page.dart';
import 'package:expense_tracker/features/budgets_cats/presentation/pages/budgets_cats_tab_page.dart';
import 'package:expense_tracker/features/categories/domain/entities/category_type.dart';
import 'package:expense_tracker/features/categories/presentation/pages/add_edit_category_screen.dart';
import 'package:expense_tracker/features/categories/presentation/pages/category_management_screen.dart';
import 'package:expense_tracker/features/dashboard/presentation/pages/dashboard_page.dart';
import 'package:expense_tracker/features/goals/presentation/pages/add_edit_goal_page.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_entity.dart';
import 'package:expense_tracker/features/groups/presentation/pages/create_group_page.dart'
    deferred as create_group;
import 'package:expense_tracker/features/groups/presentation/pages/group_detail_page.dart'
    deferred as group_detail;
import 'package:expense_tracker/features/groups/presentation/pages/group_list_page.dart';
import 'package:expense_tracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:expense_tracker/features/profile/presentation/pages/profile_setup_page.dart';
import 'package:expense_tracker/features/recurring_transactions/presentation/pages/add_edit_recurring_rule_page.dart';
import 'package:expense_tracker/features/recurring_transactions/presentation/pages/recurring_rule_list_page.dart';
import 'package:expense_tracker/features/savings/presentation/pages/savings_lab_page.dart'
    deferred as savings_lab;
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/features/subscription/presentation/upgrade_page.dart'
    deferred as upgrade;
import 'package:expense_tracker/features/settings/presentation/pages/about_page.dart'
    deferred as about;
import 'package:expense_tracker/features/settings/presentation/pages/settings_page.dart';
import 'package:expense_tracker/features/settings/presentation/pages/trash_bin_page.dart'
    deferred as trash;
import 'package:expense_tracker/features/transactions/presentation/pages/add_edit_transaction_page.dart';
import 'package:expense_tracker/features/transactions/presentation/pages/transaction_list_page.dart';
import 'package:expense_tracker/main_shell.dart';
import 'package:expense_tracker/router/e2e_route_observer.dart';
import 'package:expense_tracker/router/entity_pages.dart';
import 'package:expense_tracker/router/lazy_page.dart';
import 'package:expense_tracker/router/report_routes.dart';
import 'package:expense_tracker/ui_kit/showcase/ui_kit_showcase_page.dart'
    deferred as showcase;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

export 'package:expense_tracker/router/e2e_route_observer.dart';

class GoRouterRefreshStream extends ChangeNotifier {
  late final List<StreamSubscription<dynamic>> _subscriptions;

  GoRouterRefreshStream(List<Stream<dynamic>> streams) {
    notifyListeners();
    _subscriptions = streams
        .map(
          (stream) => stream.asBroadcastStream().listen(
            (dynamic _) => notifyListeners(),
          ),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }
}

class AppRouter {
  static final GlobalKey<NavigatorState> _rootNavigatorKey =
      GlobalKey<NavigatorState>(debugLabel: 'root');

  static final GoRouter router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: RouteNames.initialSetup,
    refreshListenable: GoRouterRefreshStream([
      sl<SessionCubit>().stream,
      sl<SettingsBloc>().stream,
    ]),
    redirect: (context, state) {
      final location = state.uri.path;
      if (const bool.fromEnvironment('E2E_MODE') == true &&
          location == '/e2e-bypass') {
        return null; // Exempt bypass page from all auth and profile guards
      }

      final sessionState = sl<SessionCubit>().state;
      final settingsState = sl<SettingsBloc>().state;
      final isLoggingIn =
          location == RouteNames.login ||
          location == RouteNames.initialSetup ||
          location == '/login-callback' ||
          location.startsWith(RouteNames.verifyOtp);

      if (sessionState is SessionLocked) {
        if (location != '/lock') return '/lock';
        return null;
      }

      final isGuestMode =
          settingsState.setupSkipped || settingsState.isInDemoMode;

      if (sessionState is SessionUnauthenticated) {
        if (isGuestMode) {
          if (location == RouteNames.initialSetup) return RouteNames.dashboard;
          return null;
        }
        if (isLoggingIn) return null;
        return RouteNames.initialSetup;
      }

      if (sessionState is SessionNeedsProfileSetup) {
        if (location == '/profile-setup' ||
            location == RouteNames.newPassword) {
          return null;
        }
        return '/profile-setup';
      }

      if (sessionState is SessionAuthenticated) {
        if (isLoggingIn ||
            location == '/lock' ||
            location == '/login-callback' ||
            location == '/profile-setup') {
          return RouteNames.dashboard;
        }
        return null;
      }

      return null;
    },
    observers: [GoRouterObserver()],
    routes: [
      GoRoute(
        path: '/ui-kit',
        builder: (context, state) => LazyPage(
          load: showcase.loadLibrary,
          builder: (_) => showcase.UiKitShowcasePage(),
        ),
      ),
      GoRoute(
        path: '/login-callback',
        builder: (context, state) =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
      GoRoute(
        path: RouteNames.newPassword,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NewPasswordPage(),
      ),
      GoRoute(path: '/lock', builder: (context, state) => const LockScreen()),
      if (const bool.fromEnvironment('E2E_MODE') == true)
        GoRoute(
          path: '/e2e-bypass',
          builder: (context, state) => const E2EBypassPage(),
        ),
      GoRoute(
        path: '/profile-setup',
        builder: (context, state) => BlocProvider<ProfileBloc>(
          create: (_) => sl<ProfileBloc>(),
          child: const ProfileSetupPage(),
        ),
      ),
      GoRoute(
        path: RouteNames.login,
        builder: (context, state) => const LoginPage(),
      ),
      GoRoute(
        path: RouteNames.verifyOtp,
        builder: (context, state) => VerifyOtpPage(
          phone: state.extra is String ? state.extra as String : '',
        ),
      ),

      GoRoute(
        path: RouteNames.initialSetup,
        name: RouteNames.initialSetup,
        builder: (context, state) => const InitialSetupScreen(),
      ),
      GoRoute(
        path: RouteNames.addExpenseWizard,
        name: RouteNames.addExpenseWizard,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => LazyPage(
          load: wizard.loadLibrary,
          builder: (_) => wizard.AddExpenseWizardPage(),
        ),
      ),
      GoRoute(
        path: RouteNames.analysis,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => BlocProvider(
          create: (_) => sl<AnalysisCubit>()..load(),
          child: LazyPage(
            load: analysis.loadLibrary,
            builder: (_) => analysis.AnalysisPage(),
          ),
        ),
      ),
      GoRoute(
        path: RouteNames.savingsLab,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => LazyPage(
          load: savings_lab.loadLibrary,
          builder: (_) => savings_lab.SavingsLabPage(),
        ),
      ),
      GoRoute(
        path: RouteNames.upgrade,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => LazyPage(
          load: upgrade.loadLibrary,
          builder: (_) => upgrade.UpgradePage(
            returnedFromCheckout:
                state.uri.queryParameters['checkout'] == 'success',
          ),
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.dashboard,
                name: RouteNames.dashboard,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: DashboardPage()),
                routes: reportRoutes(_rootNavigatorKey),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.transactionsList,
                name: RouteNames.transactionsList,
                pageBuilder: (context, state) {
                  final Map<String, dynamic> queryParams =
                      state.uri.queryParameters;
                  // Not a map when the browser restores it or another route
                  // passed something else along.
                  final extra = state.extra;
                  final filters = extra is Map ? extra['filters'] : null;
                  final filtersFromExtra = filters is Map<String, dynamic>
                      ? filters
                      : null;

                  return NoTransitionPage(
                    child: TransactionListPage(
                      initialFilters: filtersFromExtra ?? queryParams,
                    ),
                  );
                },
                routes: [
                  GoRoute(
                    path: RouteNames.addTransaction,
                    name: RouteNames.addTransaction,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) {
                      final merchantId =
                          state.uri.queryParameters['merchantId'];
                      String? merchantIdFromExtra;
                      if (state.extra is String) {
                        merchantIdFromExtra = state.extra as String;
                      } else if (state.extra is Map) {
                        final map = state.extra as Map;
                        if (map.containsKey('merchantId') &&
                            map['merchantId'] is String) {
                          merchantIdFromExtra = map['merchantId'] as String;
                        }
                      }
                      return AddEditTransactionPage(
                        merchantId: merchantId ?? merchantIdFromExtra,
                      );
                    },
                  ),
                  GoRoute(
                    path:
                        '${RouteNames.editTransaction}/:${RouteNames.paramTransactionId}',
                    name: RouteNames.editTransaction,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: editTransactionPage,
                  ),
                  GoRoute(
                    path:
                        '${RouteNames.transactionDetail}/:${RouteNames.paramTransactionId}',
                    name: RouteNames.transactionDetail,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: transactionDetailPage,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.groups,
                name: RouteNames.groups,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: GroupListPage()),
                routes: [
                  GoRoute(
                    path: 'create',
                    name: RouteNames.groupCreate,
                    builder: (context, state) => LazyPage(
                      load: create_group.loadLibrary,
                      builder: (_) => create_group.CreateGroupPage(),
                    ),
                  ),
                  GoRoute(
                    path: ':id',
                    name: RouteNames.groupDetail,
                    builder: (context, state) => LazyPage(
                      load: group_detail.loadLibrary,
                      builder: (_) => group_detail.GroupDetailPage(
                        groupId: state.pathParameters['id']!,
                      ),
                    ),
                    routes: [
                      GoRoute(
                        path: 'edit',
                        name: RouteNames.groupEdit,
                        builder: (context, state) => LazyPage(
                          load: create_group.loadLibrary,
                          builder: (_) => create_group.CreateGroupPage(
                            groupId: state.pathParameters['id']!,
                            initialGroup: state.extra is GroupEntity
                                ? state.extra as GroupEntity
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.budgetsAndCats,
                name: RouteNames.budgetsAndCats,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: BudgetsAndCatsTabPage()),
                routes: [
                  GoRoute(
                    path: RouteNames.manageCategories,
                    name: RouteNames.manageCategories,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) =>
                        const CategoryManagementScreen(),
                    routes: [
                      GoRoute(
                        path: RouteNames.addCategory,
                        name: RouteNames.addCategory,
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: (context, state) {
                          final extra = state.extra;
                          final type = extra is Map
                              ? extra['initialType']
                              : null;
                          final initialType = type is CategoryType
                              ? type
                              : null;
                          return AddEditCategoryScreen(
                            initialType: initialType,
                          );
                        },
                      ),
                      GoRoute(
                        path:
                            '${RouteNames.editCategory}/:${RouteNames.paramId}',
                        name: RouteNames.editCategory,
                        parentNavigatorKey: _rootNavigatorKey,
                        builder: editCategoryPage,
                      ),
                    ],
                  ),
                  GoRoute(
                    path: RouteNames.addBudget,
                    name: RouteNames.addBudget,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => const AddEditBudgetPage(),
                  ),
                  GoRoute(
                    path: '${RouteNames.editBudget}/:${RouteNames.paramId}',
                    name: RouteNames.editBudget,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: editBudgetPage,
                  ),
                  GoRoute(
                    path: '${RouteNames.budgetDetail}/:${RouteNames.paramId}',
                    name: RouteNames.budgetDetail,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => BudgetDetailPage(
                      budgetId: state.pathParameters[RouteNames.paramId]!,
                    ),
                  ),
                  GoRoute(
                    path: RouteNames.addGoal,
                    name: RouteNames.addGoal,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => const AddEditGoalPage(),
                  ),
                  GoRoute(
                    path: '${RouteNames.editGoal}/:${RouteNames.paramId}',
                    name: RouteNames.editGoal,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: editGoalPage,
                  ),
                  GoRoute(
                    path: '${RouteNames.goalDetail}/:${RouteNames.paramId}',
                    name: RouteNames.goalDetail,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: goalDetailPage,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.accounts,
                name: RouteNames.accounts,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: AccountsTabPage()),
                routes: [
                  GoRoute(
                    path: RouteNames.addAccount,
                    name: RouteNames.addAccount,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => const AddEditAccountPage(),
                  ),
                  GoRoute(
                    path:
                        '${RouteNames.editAccount}/:${RouteNames.paramAccountId}',
                    name: RouteNames.editAccount,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: editAccountPage,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.recurring,
                name: RouteNames.recurring,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: RecurringRuleListPage()),
                routes: [
                  GoRoute(
                    path: RouteNames.addRecurring,
                    name: RouteNames.addRecurring,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) =>
                        const AddEditRecurringRulePage(),
                  ),
                  GoRoute(
                    path: '${RouteNames.editRecurring}/:${RouteNames.paramId}',
                    name: RouteNames.editRecurring,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: editRecurringRulePage,
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: RouteNames.settings,
                name: RouteNames.settings,
                pageBuilder: (context, state) =>
                    const NoTransitionPage(child: SettingsPage()),
                routes: [
                  GoRoute(
                    path: RouteNames.about,
                    name: RouteNames.about,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => LazyPage(
                      load: about.loadLibrary,
                      builder: (_) => about.AboutPage(),
                    ),
                  ),
                  GoRoute(
                    path: RouteNames.trashBin,
                    name: RouteNames.trashBin,
                    parentNavigatorKey: _rootNavigatorKey,
                    builder: (context, state) => LazyPage(
                      load: trash.loadLibrary,
                      builder: (_) => trash.TrashBinPage(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
