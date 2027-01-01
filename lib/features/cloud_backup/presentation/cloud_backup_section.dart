import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_dialog.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_card.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_section.dart';
import 'package:expense_tracker/ui_kit/components/lists/app_list_tile.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

String _when(DateTime time) =>
    DateFormat.yMMMd().add_jm().format(time.toLocal());

Future<void> _restore(BuildContext context, CloudBackup backup) async {
  final cubit = context.read<CloudBackupCubit>();
  final confirmed = await AppDialog.show<bool>(
    context: context,
    title: 'Restore this backup?',
    content:
        'From ${_when(backup.createdAt)}, with ${backup.records} entries. It '
        'replaces the personal data on this device.',
    confirmLabel: 'Restore',
    cancelLabel: 'Cancel',
    onConfirm: () => Navigator.of(context, rootNavigator: true).pop(true),
  );
  if (confirmed != true) return;
  final restored = await cubit.restore(backup);
  if (!context.mounted) return;
  AppToast.show(
    context,
    restored
        ? 'Your data is back'
        : 'Could not restore. Your data on this device is unchanged.',
    type: restored ? AppToastType.success : AppToastType.error,
  );
}

/// Turns backup on and off and brings a copy back.
class CloudBackupSection extends StatelessWidget {
  const CloudBackupSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CloudBackupCubit>().state;
    final cubit = context.read<CloudBackupCubit>();
    final color = context.kit.colors.textPrimary;

    return AppSection(
      title: 'Cloud backup',
      child: Column(
        children: [
          AppListTile(
            leading: Icon(Icons.cloud_done_outlined, color: color),
            title: const Text('Back up automatically'),
            subtitle: Text(_status(state)),
            trailing: Switch(
              key: const ValueKey('cloud_backup_switch'),
              value: state.isOn,
              onChanged: !state.isSignedIn || state.isBusy
                  ? null
                  : (on) => on ? cubit.turnOn() : _turnOff(context),
            ),
            onTap: state.isSignedIn
                ? null
                : () => context.push(RouteNames.login),
          ),
          if (state.status == CloudBackupStatus.choose) const BackupChoice(),
          if (state.isOn && state.status != CloudBackupStatus.choose)
            AppListTile(
              leading: Icon(Icons.backup_outlined, color: color),
              title: const Text('Back up now'),
              onTap: state.isBusy ? null : cubit.backUp,
            ),
          if (state.backups.isNotEmpty)
            AppListTile(
              leading: Icon(Icons.history_rounded, color: color),
              title: const Text('Restore a backup'),
              onTap: state.isBusy ? null : () => _pick(context, state.backups),
            ),
        ],
      ),
    );
  }

  static String _status(CloudBackupState state) {
    if (!state.isSignedIn) return 'Sign in to keep a copy of your data';
    final latest = state.latest;
    return switch (state.status) {
      CloudBackupStatus.working => 'Working on it…',
      CloudBackupStatus.failed =>
        'Could not reach the server. It is tried again by itself.',
      CloudBackupStatus.choose => 'There is a copy from another time',
      CloudBackupStatus.idle when !state.isOn =>
        'Your transactions, budgets and goals are only on this device',
      CloudBackupStatus.idle =>
        latest == null
            ? 'Nothing to back up yet'
            : 'Last copy: ${_when(latest.createdAt)}',
    };
  }

  Future<void> _turnOff(BuildContext context) async {
    final cubit = context.read<CloudBackupCubit>();
    final deleteCopies = await AppDialog.show<bool>(
      context: context,
      title: 'Turn off backup?',
      content: 'New entries will then only be on this device.',
      confirmLabel: 'Turn off',
      onConfirm: () => Navigator.of(context, rootNavigator: true).pop(false),
      cancelLabel: 'Turn off and delete copies',
      onCancel: () => Navigator.of(context, rootNavigator: true).pop(true),
    );
    if (deleteCopies != null) await cubit.turnOff(deleteCopies: deleteCopies);
  }

  Future<void> _pick(BuildContext context, List<CloudBackup> backups) async {
    final picked = await showModalBottomSheet<CloudBackup>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final backup in backups)
              AppListTile(
                title: Text(_when(backup.createdAt)),
                subtitle: Text('${backup.records} entries'),
                onTap: () => Navigator.pop(sheet, backup),
              ),
          ],
        ),
      ),
    );
    if (picked != null && context.mounted) await _restore(context, picked);
  }
}

/// Asks which data to keep when the server has some this device never saw.
/// Takes no space otherwise.
class BackupChoice extends StatelessWidget {
  const BackupChoice({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CloudBackupCubit>().state;
    final latest = state.latest;
    if (state.status != CloudBackupStatus.choose || latest == null) {
      return const SizedBox.shrink();
    }
    final kit = context.kit;
    return AppCard(
      key: const ValueKey('backup_choice'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your data is in the cloud', style: kit.typography.title),
          kit.spacing.gapXs,
          Text(
            'Saved ${_when(latest.createdAt)}, with ${latest.records} entries. '
            'Bring it to this device?',
            style: kit.typography.body,
          ),
          kit.spacing.gapMd,
          AppButton(
            label: 'Restore',
            onPressed: () => _restore(context, latest),
          ),
          kit.spacing.gapXs,
          AppButton(
            label: 'Keep what is here',
            variant: AppButtonVariant.ghost,
            onPressed: context.read<CloudBackupCubit>().keepThisDevice,
          ),
        ],
      ),
    );
  }
}
