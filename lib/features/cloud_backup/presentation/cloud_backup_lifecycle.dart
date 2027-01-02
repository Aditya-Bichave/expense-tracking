import 'dart:async';

import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// Saves what is waiting when the app is left, and tries again on return.
class CloudBackupLifecycle extends StatefulWidget {
  const CloudBackupLifecycle({super.key, required this.child});

  final Widget child;

  @override
  State<CloudBackupLifecycle> createState() => _CloudBackupLifecycleState();
}

class _CloudBackupLifecycleState extends State<CloudBackupLifecycle> {
  late final AppLifecycleListener _listener;
  @override
  void initState() {
    super.initState();
    final backup = context.read<CloudBackupCubit>();
    _listener = AppLifecycleListener(
      onHide: () => unawaited(backup.flush()),
      onShow: () => unawaited(backup.resume()),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
