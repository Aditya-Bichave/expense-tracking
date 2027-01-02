import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/auth/domain/auth_input.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_card.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:expense_tracker/ui_kit/glass/liquid_glass.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

enum _Method { email, phone }

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Method _method = _Method.email;
  bool _createAccount = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _send(AuthEvent event) => context.read<AuthBloc>().add(event);

  void _complain(String message) =>
      AppToast.show(context, message, type: AppToastType.error);

  void _submitPhone() {
    final phone = AuthInput.phone(
      _phone.text,
      countryCode: context.read<SettingsBloc>().state.selectedCountryCode,
    );
    if (phone == null) {
      _complain(
        'Please enter a valid phone number with its country code '
        '(e.g. +49 1512 3456789)',
      );
    } else {
      _send(AuthLoginRequested(phone));
    }
  }

  void _withEmail(void Function(String email) then) {
    final email = AuthInput.email(_email.text);
    if (email == null) {
      _complain('Please enter a valid email address');
    } else {
      then(email);
    }
  }

  void _submitPassword() => _withEmail((email) {
    if (_createAccount && !AuthInput.isPassword(_password.text)) {
      _complain('Use at least ${AuthInput.minPasswordLength} characters');
    } else if (_password.text.isEmpty) {
      _complain('Please enter your password');
    } else {
      _send(
        AuthPasswordSubmitted(
          email,
          _password.text,
          createAccount: _createAccount,
        ),
      );
    }
  });

  void _onState(BuildContext context, AuthState state) {
    void tell(String message) =>
        AppToast.show(context, message, type: AppToastType.success);
    switch (state) {
      case AuthOtpSent(:final phone):
        context.push(RouteNames.verifyOtp, extra: phone);
      case AuthMagicLinkSent(:final email):
        tell('Magic link sent to $email');
      case AuthConfirmationSent(:final email):
        tell('Almost there. Confirm the link we sent to $email');
      case AuthPasswordResetSent(:final email):
        tell('If $email has an account, a reset link is on its way');
      case AuthError(:final message):
        _complain(message);
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return AppScaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        leading: BackButton(
          onPressed: () => context.canPop()
              ? context.pop()
              : context.go(RouteNames.initialSetup),
        ),
      ),
      body: BlocConsumer<AuthBloc, AuthState>(
        listener: _onState,
        builder: (context, state) {
          final busy = state is AuthLoading;
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GlassEntrance(
                        child: Text(
                          _createAccount ? 'Start saving' : 'Welcome back',
                          style: kit.typography.display,
                        ),
                      ),
                      const SizedBox(height: 24),
                      GlassEntrance(index: 1, child: _providers(busy)),
                      const SizedBox(height: 20),
                      _Or(style: kit.typography.body),
                      const SizedBox(height: 20),
                      GlassEntrance(
                        index: 2,
                        child: AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SegmentedButton<_Method>(
                                segments: const [
                                  ButtonSegment(
                                    value: _Method.email,
                                    label: Text('Email'),
                                    icon: Icon(Icons.alternate_email_rounded),
                                  ),
                                  ButtonSegment(
                                    value: _Method.phone,
                                    label: Text('Phone'),
                                    icon: Icon(Icons.phone_iphone_rounded),
                                  ),
                                ],
                                selected: {_method},
                                showSelectedIcon: false,
                                onSelectionChanged: (selection) =>
                                    setState(() => _method = selection.single),
                              ),
                              const SizedBox(height: 20),
                              AnimatedSize(
                                duration: const Duration(milliseconds: 260),
                                curve: Curves.easeOutCubic,
                                alignment: Alignment.topCenter,
                                child: _method == _Method.email
                                    ? _emailForm(busy)
                                    : _phoneForm(busy),
                              ),
                            ],
                          ),
                        ),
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

  Widget _providers(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (provider, name, icon) in [
        (OAuthProvider.google, 'Google', Icons.g_mobiledata_rounded),
        // Apple requires its own sign-in next to any other provider's.
        (OAuthProvider.apple, 'Apple', Icons.apple_rounded),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: OutlinedButton.icon(
            key: ValueKey('login_${provider.name}'),
            onPressed: busy
                ? null
                : () => _send(AuthProviderRequested(provider)),
            icon: Icon(icon, size: 26),
            label: Text('Continue with $name'),
          ),
        ),
    ],
  );

  Widget _emailForm(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTextField(
        controller: _email,
        label: 'Email Address',
        hint: 'you@example.com',
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textCapitalization: TextCapitalization.none,
      ),
      const SizedBox(height: 14),
      AppTextField(
        key: const ValueKey('login_password'),
        controller: _password,
        label: 'Password',
        helperText: _createAccount
            ? 'At least ${AuthInput.minPasswordLength} characters'
            : null,
        obscureText: !_showPassword,
        autofillHints: [
          _createAccount ? AutofillHints.newPassword : AutofillHints.password,
        ],
        onSubmitted: busy ? null : (_) => _submitPassword(),
        suffixIcon: IconButton(
          tooltip: _showPassword ? 'Hide password' : 'Show password',
          onPressed: () => setState(() => _showPassword = !_showPassword),
          icon: Icon(
            _showPassword
                ? Icons.visibility_off_rounded
                : Icons.visibility_rounded,
          ),
        ),
      ),
      const SizedBox(height: 18),
      AppButton(
        label: _createAccount ? 'Create account' : 'Sign in',
        onPressed: busy ? null : _submitPassword,
        isLoading: busy,
        isFullWidth: true,
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          TextButton(
            onPressed: busy
                ? null
                : () => _withEmail(
                    (email) => _send(AuthLoginWithMagicLinkRequested(email)),
                  ),
            child: const Text('Send Magic Link'),
          ),
          if (!_createAccount)
            TextButton(
              onPressed: busy
                  ? null
                  : () => _withEmail(
                      (email) => _send(AuthPasswordResetRequested(email)),
                    ),
              child: const Text('Forgot password?'),
            ),
          TextButton(
            onPressed: () => setState(() => _createAccount = !_createAccount),
            child: Text(
              _createAccount ? 'I have an account' : 'Create an account',
            ),
          ),
        ],
      ),
    ],
  );

  Widget _phoneForm(bool busy) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTextField(
        controller: _phone,
        label: 'Phone Number',
        hint: '+91 98765 43210',
        keyboardType: TextInputType.phone,
        textCapitalization: TextCapitalization.none,
      ),
      const SizedBox(height: 18),
      AppButton(
        label: 'Send OTP',
        onPressed: busy ? null : _submitPhone,
        isLoading: busy,
        isFullWidth: true,
      ),
    ],
  );
}

class _Or extends StatelessWidget {
  const _Or({required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(child: Divider()),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text('or', style: style),
      ),
      const Expanded(child: Divider()),
    ],
  );
}
