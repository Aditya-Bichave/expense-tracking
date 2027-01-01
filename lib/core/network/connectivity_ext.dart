import 'package:connectivity_plus/connectivity_plus.dart';

extension ConnectivityResultsExt on List<ConnectivityResult> {
  /// Whether any network is available, including ethernet and VPN.
  bool get isOnline => any((result) => result != ConnectivityResult.none);
}
