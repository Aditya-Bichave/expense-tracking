import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/auth/domain/usecases/login_with_otp_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/login_with_magic_link_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/verify_otp_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/logout_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/get_current_user_usecase.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/core/services/notification_service.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final LoginWithOtpUseCase _loginWithOtpUseCase;
  final LoginWithMagicLinkUseCase _loginWithMagicLinkUseCase;
  final VerifyOtpUseCase _verifyOtpUseCase;
  final LogoutUseCase _logoutUseCase;
  final GetCurrentUserUseCase _getCurrentUserUseCase;
  final NotificationService _notificationService;
  final AuthRepository _authRepository;

  AuthBloc(
    this._loginWithOtpUseCase,
    this._loginWithMagicLinkUseCase,
    this._verifyOtpUseCase,
    this._logoutUseCase,
    this._getCurrentUserUseCase,
    this._notificationService,
    this._authRepository,
  ) : super(AuthInitial()) {
    on<AuthCheckStatus>(_onCheckStatus);
    on<AuthLoginRequested>(_onLoginRequested);
    on<AuthLoginWithMagicLinkRequested>(_onLoginWithMagicLinkRequested);
    on<AuthVerifyOtpRequested>(_onVerifyOtpRequested);
    on<AuthProviderRequested>(_onProviderRequested);
    on<AuthPasswordSubmitted>(_onPasswordSubmitted);
    on<AuthPasswordResetRequested>(_onPasswordResetRequested);
    on<AuthPasswordChanged>(_onPasswordChanged);
    on<AuthLogoutRequested>(_onLogoutRequested);
    on<AuthAccountDeletionRequested>(_onAccountDeletionRequested);
  }

  void _onCheckStatus(AuthCheckStatus event, Emitter<AuthState> emit) {
    final result = _getCurrentUserUseCase();
    result.fold((failure) => emit(AuthUnauthenticated()), (user) {
      if (user != null) {
        emit(AuthAuthenticated(user));
        if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
          _notificationService.syncDeviceToken();
        }
      } else {
        emit(AuthUnauthenticated());
      }
    });
  }

  Future<void> _onLoginRequested(
    AuthLoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _loginWithOtpUseCase(event.phone);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthOtpSent(event.phone)),
    );
  }

  Future<void> _onLoginWithMagicLinkRequested(
    AuthLoginWithMagicLinkRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _loginWithMagicLinkUseCase(event.email);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthMagicLinkSent(event.email)),
    );
  }

  Future<void> _onVerifyOtpRequested(
    AuthVerifyOtpRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _verifyOtpUseCase(
      phone: event.phone,
      token: event.token,
    );
    result.fold((failure) => emit(AuthError(failure.message)), (response) {
      if (response.user != null) {
        emit(AuthAuthenticated(response.user!));
        if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
          _notificationService.syncDeviceToken();
        }
      } else {
        emit(const AuthError("Login failed: No user returned"));
      }
    });
  }

  Future<void> _onLogoutRequested(
    AuthLogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
      await _notificationService.deleteDeviceToken();
    }
    final result = await _logoutUseCase();
    result.fold(
      // Still signed in. Saying otherwise would leave the data on a device
      // its owner believes to be signed out.
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthUnauthenticated()),
    );
  }

  Future<void> _onAccountDeletionRequested(
    AuthAccountDeletionRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _authRepository.deleteAccount();
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthUnauthenticated()),
    );
  }

  Future<void> _onProviderRequested(
    AuthProviderRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _authRepository.signInWithProvider(event.provider);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthWaitingForProvider()),
    );
  }

  Future<void> _onPasswordSubmitted(
    AuthPasswordSubmitted event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = event.createAccount
        ? await _authRepository.signUpWithPassword(event.email, event.password)
        : await _authRepository.signInWithPassword(event.email, event.password);
    result.fold((failure) => emit(AuthError(failure.message)), (response) {
      final user = response.user;
      if (user != null && response.session != null) {
        emit(AuthAuthenticated(user));
        if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
          _notificationService.syncDeviceToken();
        }
      } else {
        emit(AuthConfirmationSent(event.email));
      }
    });
  }

  Future<void> _onPasswordResetRequested(
    AuthPasswordResetRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _authRepository.sendPasswordReset(event.email);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthPasswordResetSent(event.email)),
    );
  }

  Future<void> _onPasswordChanged(
    AuthPasswordChanged event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    final result = await _authRepository.updatePassword(event.password);
    result.fold(
      (failure) => emit(AuthError(failure.message)),
      (_) => emit(AuthPasswordUpdated()),
    );
  }
}
