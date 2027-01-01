import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/subscription/presentation/subscription_cubit.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_section.dart';
import 'package:expense_tracker/ui_kit/components/lists/app_list_tile.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// The plan for everyone; sign-in details and deletion for those with an
/// account.
class AccountSettingsSection extends StatelessWidget {
  const AccountSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.kit.colors;
    final plan = context.watch<SubscriptionCubit>().state;
    final busy = context.watch<AuthBloc>().state is AuthLoading;

    return AppSection(
      title: 'Account',
      child: Column(
        children: [
          AppListTile(
            leading: Icon(
              Icons.workspace_premium_rounded,
              color: colors.textPrimary,
            ),
            title: Text(plan.isPro ? 'Pro' : 'Free plan'),
            subtitle: Text(
              plan.isPro ? 'Manage your plan' : 'See what Pro adds',
            ),
            onTap: () => context.push(RouteNames.upgrade),
          ),
          if (plan.isSignedIn) ...[
            AppListTile(
              leading: Icon(Icons.password_rounded, color: colors.textPrimary),
              title: const Text('Set a new password'),
              onTap: () => context.push(RouteNames.newPassword),
            ),
            AppListTile(
              leading: Icon(Icons.person_remove_outlined, color: colors.error),
              title: Text(
                'Delete account',
                style: TextStyle(color: colors.error),
              ),
              onTap: busy ? null : () => _confirmDeletion(context),
            ),
          ] else
            AppListTile(
              leading: Icon(Icons.login_rounded, color: colors.textPrimary),
              title: const Text('Sign in'),
              subtitle: const Text('Sync your groups and keep your plan'),
              onTap: () => context.push(RouteNames.login),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmDeletion(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );
    if (confirmed == true && context.mounted) {
      context.read<AuthBloc>().add(const AuthAccountDeletionRequested());
    }
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  bool _typed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Delete your account?'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'This can’t be undone. It ends your plan right away without a '
          'refund, and erases your profile and everything on this device. '
          'Expenses in groups you share stay, under “Deleted user”.\n\n'
          'Type DELETE to confirm.',
        ),
        const SizedBox(height: 16),
        TextField(
          autofocus: true,
          onChanged: (text) => setState(() => _typed = text.trim() == 'DELETE'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Keep my account'),
      ),
      TextButton(
        onPressed: _typed ? () => Navigator.pop(context, true) : null,
        style: TextButton.styleFrom(
          foregroundColor: Theme.of(context).colorScheme.error,
        ),
        child: const Text('Delete account'),
      ),
    ],
  );
}
