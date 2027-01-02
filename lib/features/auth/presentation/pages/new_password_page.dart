import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/auth/domain/auth_input.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_card.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Opens after a password reset link, which has already signed the user in.
class NewPasswordPage extends StatefulWidget {
  const NewPasswordPage({super.key});

  @override
  State<NewPasswordPage> createState() => _NewPasswordPageState();
}

class _NewPasswordPageState extends State<NewPasswordPage> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _close() =>
      context.canPop() ? context.pop() : context.go(RouteNames.dashboard);

  void _submit() {
    if (AuthInput.isPassword(_password.text)) {
      context.read<AuthBloc>().add(AuthPasswordChanged(_password.text));
    } else {
      AppToast.show(
        context,
        'Use at least ${AuthInput.minPasswordLength} characters',
        type: AppToastType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => AppScaffold(
    appBar: AppBar(
      title: const Text('New password'),
      leading: CloseButton(onPressed: _close),
    ),
    body: BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthPasswordUpdated) {
          AppToast.show(
            context,
            'Password changed',
            type: AppToastType.success,
          );
          _close();
        } else if (state is AuthError) {
          AppToast.show(
            context,
            plainMessage(state.message),
            type: AppToastType.error,
          );
        }
      },
      builder: (context, state) {
        final busy = state is AuthLoading;
        return Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofocus: true,
                      autofillHints: const [AutofillHints.newPassword],
                      onSubmitted: busy ? null : (_) => _submit(),
                      decoration: const InputDecoration(
                        labelText: 'New password',
                        helperText:
                            'At least ${AuthInput.minPasswordLength} characters',
                      ),
                    ),
                    const SizedBox(height: 18),
                    AppButton(
                      label: 'Save',
                      onPressed: busy ? null : _submit,
                      isLoading: busy,
                      isFullWidth: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}
