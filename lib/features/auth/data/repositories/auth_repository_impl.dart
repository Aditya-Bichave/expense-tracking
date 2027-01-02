import 'package:expense_tracker/core/utils/logger.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/auth/data/auth_error_messages.dart';
import 'package:expense_tracker/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/features/profile/domain/repositories/profile_repository.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;

  AuthRepositoryImpl(this._remoteDataSource);

  Future<Either<Failure, T>> _attempt<T>(Future<T> Function() action) async {
    try {
      return Right(await action());
    } catch (e) {
      log.warning('Authentication failed: ${e.runtimeType}');
      return Left(ServerFailure(describeAuthError(e)));
    }
  }

  @override
  Future<Either<Failure, void>> signInWithOtp(String phone) =>
      _attempt(() => _remoteDataSource.signInWithOtp(phone: phone));

  @override
  Future<Either<Failure, void>> signInWithMagicLink(String email) =>
      _attempt(() => _remoteDataSource.signInWithMagicLink(email: email));

  @override
  Future<Either<Failure, AuthResponse>> signInAnonymously() =>
      _attempt(_remoteDataSource.signInAnonymously);

  @override
  Future<Either<Failure, void>> signInWithProvider(OAuthProvider provider) =>
      _attempt(() async {
        if (!await _remoteDataSource.signInWithProvider(provider)) {
          throw const AuthException('The sign-in page could not be opened.');
        }
      });

  @override
  Future<Either<Failure, AuthResponse>> signInWithPassword(
    String email,
    String password,
  ) => _attempt(
    () =>
        _remoteDataSource.signInWithPassword(email: email, password: password),
  );

  @override
  Future<Either<Failure, AuthResponse>> signUpWithPassword(
    String email,
    String password,
  ) => _attempt(
    () =>
        _remoteDataSource.signUpWithPassword(email: email, password: password),
  );

  @override
  Future<Either<Failure, void>> sendPasswordReset(String email) =>
      _attempt(() => _remoteDataSource.sendPasswordReset(email: email));

  @override
  Future<Either<Failure, void>> updatePassword(String password) =>
      _attempt(() => _remoteDataSource.updatePassword(password));

  @override
  Future<Either<Failure, AuthResponse>> verifyOtp({
    required String phone,
    required String token,
  }) => _attempt(() => _remoteDataSource.verifyOtp(phone: phone, token: token));

  @override
  Future<Either<Failure, void>> signOut() async {
    try {
      await _remoteDataSource.signOut();
    } catch (e) {
      // Supabase drops the local session before telling the server, so a
      // failed request can still have signed the user out of this device.
      if (_hasSession()) return Left(ServerFailure(e.toString()));
      log.warning('Signed out locally; the server was not reached: $e');
    }
    await _clearLocalUserData();
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> deleteAccount() async {
    final deleted = await _attempt(_remoteDataSource.deleteAccount);
    return deleted.fold((failure) async => Left(failure), (_) => signOut());
  }

  bool _hasSession() {
    try {
      return _remoteDataSource.getCurrentUser() != null;
    } catch (_) {
      return false;
    }
  }

  /// Each step runs even if another fails: logout must always complete, and
  /// must leave as little of the user's data behind as possible.
  Future<void> _clearLocalUserData() async {
    Future<void> attempt(String what, Future<void> Function() clear) async {
      try {
        await clear();
      } catch (e, s) {
        log.severe('Logout failed to clear $what: $e\n$s');
      }
    }

    void logFailure(String what, Either<Failure, void> result) => result.fold(
      (failure) =>
          log.severe('Logout failed to clear $what: ${failure.message}'),
      (_) {},
    );

    await attempt('local data', () async {
      logFailure(
        'local data',
        await sl<DataManagementRepository>().clearAllData(),
      );
    });
    await attempt('what is on the screen', () async => publishAllDataCleared());
    await attempt('profile', () async {
      logFailure('profile', await sl<ProfileRepository>().clearProfileCache());
    });
    await attempt(
      'credentials',
      () => sl<SecureStorageService>().clearUserCredentials(),
    );
  }

  @override
  Either<Failure, User?> getCurrentUser() {
    try {
      return Right(_remoteDataSource.getCurrentUser());
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Stream<AuthState> get authStateChanges => _remoteDataSource.authStateChanges;
}
