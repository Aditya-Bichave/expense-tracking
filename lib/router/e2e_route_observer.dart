import 'package:expense_tracker/core/utils/e2e_ready.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:flutter/widgets.dart';

/// Logs navigation and tells the browser tests when a page has settled.
class GoRouterObserver extends NavigatorObserver {
  void _report(String action, Route<dynamic>? from, Route<dynamic>? to) {
    log.fine('[Router] $action: ${_name(from)} -> ${_name(to)}');
    WidgetsBinding.instance.addPostFrameCallback((_) => signalE2EReady());
  }

  /// Arguments can hold personal data such as a phone number, so only their
  /// type is logged.
  static String? _name(Route<dynamic>? route) =>
      route?.settings.name ?? route?.settings.arguments?.runtimeType.toString();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report('Pushed', previousRoute, route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report('Popped', route, previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _report('Removed', route, previousRoute);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _report('Replaced', oldRoute, newRoute);
}
