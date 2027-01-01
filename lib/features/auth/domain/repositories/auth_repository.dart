import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRepository {
  Future<Either<Failure, void>> signInWithOtp(String phone);
  Future<Either<Failure, void>> signInWithMagicLink(String email);
  Future<Either<Failure, AuthResponse>> signInAnonymously();
  Future<Either<Failure, void>> signInWithProvider(OAuthProvider provider);
  Future<Either<Failure, AuthResponse>> signInWithPassword(
    String email,
    String password,
  );
  Future<Either<Failure, AuthResponse>> signUpWithPassword(
    String email,
    String password,
  );
  Future<Either<Failure, void>> sendPasswordReset(String email);
  Future<Either<Failure, void>> updatePassword(String password);
  Future<Either<Failure, AuthResponse>> verifyOtp({
    required String phone,
    required String token,
  });
  Future<Either<Failure, void>> signOut();

  /// Deletes the account and, like [signOut], what is on this device.
  Future<Either<Failure, void>> deleteAccount();
  Either<Failure, User?> getCurrentUser();
  Stream<AuthState> get authStateChanges;
}
