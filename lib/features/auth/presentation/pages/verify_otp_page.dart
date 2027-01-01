import 'dart:async';

import 'package:expense_tracker/core/constants/route_names.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/ui_kit/components/buttons/app_button.dart';
import 'package:expense_tracker/ui_kit/components/feedback/app_toast.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_gap.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_nav_bar.dart';
import 'package:expense_tracker/ui_kit/components/foundations/app_scaffold.dart';
import 'package:expense_tracker/ui_kit/components/inputs/app_text_field.dart';
import 'package:expense_tracker/ui_kit/components/typography/app_text.dart';
import 'package:expense_tracker/ui_kit/theme/app_theme_ext.dart';
import 'package:expense_tracker/core/error/plain_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class VerifyOtpPage extends StatefulWidget {
  final String phone;

  const VerifyOtpPage({super.key, required this.phone});

  /// How long to wait before another text can be sent.
  static const resendAfter = Duration(seconds: 30);

  @override
  State<VerifyOtpPage> createState() => _VerifyOtpPageState();
}

class _VerifyOtpPageState extends State<VerifyOtpPage> {
  final _tokenController = TextEditingController();
  Timer? _resendTimer;
  bool _canResend = false;

  @override
  void initState() {
    super.initState();
    if (widget.phone.isEmpty) {
      // A browser refresh loses the number, and a code is of no use without.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(RouteNames.login);
      });
    } else {
      _holdResend();
    }
  }

  void _holdResend() {
    _canResend = false;
    _resendTimer?.cancel();
    _resendTimer = Timer(VerifyOtpPage.resendAfter, () {
      if (mounted) setState(() => _canResend = true);
    });
  }

  void _resend() {
    setState(_holdResend);
    context.read<AuthBloc>().add(AuthLoginRequested(widget.phone));
  }

  void _verify() {
    final token = _tokenController.text.trim();
    if (token.isNotEmpty) {
      context.read<AuthBloc>().add(AuthVerifyOtpRequested(widget.phone, token));
    } else {
      AppToast.show(context, 'Please enter the OTP', type: AppToastType.error);
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final kit = context.kit;

    return AppScaffold(
      appBar: AppNavBar(
        title: 'Verify OTP',
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(RouteNames.login);
            }
          },
        ),
      ),
      body: BlocListener<AuthBloc, AuthState>(
        listener: (context, state) {
          if (state is AuthAuthenticated) {
            context.go(RouteNames.dashboard);
          } else if (state is AuthError) {
            AppToast.show(
              context,
              plainMessage(state.message),
              type: AppToastType.error,
            );
          }
        },
        child: Center(
          child: SingleChildScrollView(
            padding: kit.spacing.allMd,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                children: [
                  AppText(
                    'Enter OTP sent to ${widget.phone}',
                    style: AppTextStyle.bodyStrong,
                    textAlign: TextAlign.center,
                  ),
                  AppGap.lg(context),
                  AppTextField(
                    controller: _tokenController,
                    label: 'OTP',
                    keyboardType: TextInputType.number,
                    textCapitalization: TextCapitalization.none,
                  ),
                  AppGap.md(context),
                  BlocBuilder<AuthBloc, AuthState>(
                    builder: (context, state) {
                      final isLoading = state is AuthLoading;
                      return AppButton(
                        label: 'Verify',
                        onPressed: isLoading ? null : _verify,
                        isLoading: isLoading,
                        isFullWidth: true,
                      );
                    },
                  ),
                  AppGap.md(context),
                  TextButton(
                    onPressed: _canResend ? _resend : null,
                    child: Text(
                      _canResend
                          ? 'Send a new code'
                          : 'You can get a new code in '
                                '${VerifyOtpPage.resendAfter.inSeconds} seconds',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
