import 'package:expense_tracker/core/utils/logger.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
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

  @override
  Future<Either<Failure, void>> signInWithOtp(String phone) async {
    try {
      await _remoteDataSource.signInWithOtp(phone: phone);
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> signInWithMagicLink(String email) async {
    try {
      await _remoteDataSource.signInWithMagicLink(email: email);
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResponse>> signInAnonymously() async {
    try {
      final response = await _remoteDataSource.signInAnonymously();
      return Right(response);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AuthResponse>> verifyOtp({
    required String phone,
    required String token,
  }) async {
    try {
      final response = await _remoteDataSource.verifyOtp(
        phone: phone,
        token: token,
      );
      return Right(response);
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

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
