import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:expense_tracker/core/auth/session_state.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/profile/domain/repositories/profile_repository.dart';
import 'package:expense_tracker/features/profile/domain/entities/user_profile.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/utils/e2e_mode.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SessionCubit extends Cubit<SessionState> {
  final AuthRepository _authRepository;
  final ProfileRepository _profileRepository;
  final SecureStorageService _secureStorageService;
  StreamSubscription? _authSubscription;

  SessionCubit(
    this._authRepository,
    this._profileRepository,
    this._secureStorageService,
  ) : super(SessionUnauthenticated()) {
    _init();
  }

  Future<void> _init() async {
    _authSubscription = _authRepository.authStateChanges.listen((authState) {
      if (authState.event == AuthChangeEvent.signedOut) {
        emit(SessionUnauthenticated());
      } else if (authState.event == AuthChangeEvent.signedIn ||
          authState.event == AuthChangeEvent.initialSession) {
        checkSession();
      } else if (authState.event == AuthChangeEvent.passwordRecovery) {
        // The reset link also signs the user in.
        checkSession();
      }
      // A failed token refresh arrives as an error. It does not end the
      // session, and without a handler it would be an uncaught exception.
    }, onError: (Object e) => log.warning('Auth stream error: $e'));

    if (E2EMode.enabled) {
      unawaited(
        checkSession().catchError((e, s) {
          log.severe('Silent failure in E2E checkSession: $e\n$s');
        }),
      );
    }
  }

  @override
  Future<void> close() {
    _authSubscription?.cancel();
    return super.close();
  }

  Future<void> checkSession({bool background = false}) async {
    if (E2EMode.enabled) {
      await _loadLocalE2EProfile();
      return;
    }

    final userResult = _authRepository.getCurrentUser();
    await userResult.fold((failure) async => emit(SessionUnauthenticated()), (
      user,
    ) async {
      if (user == null) {
        emit(SessionUnauthenticated());
        return;
      }

      final isLockEnabled = await _secureStorageService.isBiometricEnabled();
      if (state is SessionLocked) return;

      if (isLockEnabled) {
        emit(SessionLocked());
        return;
      }

      await _loadProfile(user, background: background);
    });
  }

  Future<void> _loadProfile(User user, {bool background = false}) async {
    final localResult = await _profileRepository.getProfile(
      forceRefresh: false,
    );

    localResult.fold(
      (failure) async {
        await _fetchRemoteProfile(user, background: background);
      },
      (profile) {
        _validateAndEmit(user, profile);
        _fetchRemoteProfile(user, background: true);
      },
    );
  }

  Future<void> _loadLocalE2EProfile() async {
    final localResult = await _profileRepository.getProfile(
      forceRefresh: false,
    );
    localResult.fold((failure) => emit(SessionUnauthenticated()), (profile) {
      if (profile.fullName == null || (profile.fullName?.isEmpty ?? true)) {
        emit(SessionUnauthenticated());
      } else {
        emit(SessionAuthenticated(profile));
      }
    });
  }

  Future<void> _fetchRemoteProfile(User user, {bool background = false}) async {
    if (isClosed) return;
    final remoteResult = await _profileRepository.getProfile(
      forceRefresh: true,
    );
    if (isClosed) return;

    remoteResult.fold(
      (failure) {
        if (background) return;
        if (failure is NotFoundFailure) {
          emit(SessionNeedsProfileSetup(user));
          return;
        }
        // No connection, most likely. Asking for the profile again would
        // overwrite the one on the server; the next check loads it.
        emit(
          SessionAuthenticated(
            UserProfile(
              id: user.id,
              email: user.email,
              phone: user.phone,
              currency: 'INR',
              timezone: 'Asia/Kolkata',
            ),
          ),
        );
      },
      (profile) {
        // While this was on its way the app may have been locked, or the user
        // may have signed out.
        if (background &&
            (state is SessionLocked || state is SessionUnauthenticated)) {
          return;
        }
        _validateAndEmit(user, profile);
      },
    );
  }

  void _validateAndEmit(User user, UserProfile profile) {
    if (profile.fullName == null || (profile.fullName?.isEmpty ?? true)) {
      emit(SessionNeedsProfileSetup(user));
    } else {
      emit(SessionAuthenticated(profile));
    }
  }

  Future<void> unlock() async {
    final userResult = _authRepository.getCurrentUser();
    await userResult.fold((l) async => emit(SessionUnauthenticated()), (
      user,
    ) async {
      if (user != null) {
        await _loadProfile(user);
      } else {
        emit(SessionUnauthenticated());
      }
    });
  }

  void lock() {
    emit(SessionLocked());
  }

  void profileSetupCompleted() {
    checkSession();
  }
}
