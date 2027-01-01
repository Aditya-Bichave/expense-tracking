import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract class AuthRemoteDataSource {
  Future<void> signInWithOtp({required String phone});
  Future<void> signInWithMagicLink({required String email});
  Future<AuthResponse> signInAnonymously();

  /// Opens the provider's sign-in page. The session arrives later, through
  /// [authStateChanges], when that page sends the user back.
  Future<bool> signInWithProvider(OAuthProvider provider);
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  });
  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
  });
  Future<void> sendPasswordReset({required String email});
  Future<void> updatePassword(String password);
  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
  });
  Future<void> signOut();

  /// Deletes the account on the server. The caller still has to sign out.
  Future<void> deleteAccount();
  User? getCurrentUser();
  Stream<AuthState> get authStateChanges;
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final SupabaseClient _client;

  AuthRemoteDataSourceImpl(this._client);

  @override
  Future<void> signInWithOtp({required String phone}) async {
    await _client.auth.signInWithOtp(phone: phone);
  }

  @override
  Future<void> signInWithMagicLink({required String email}) async {
    await _client.auth.signInWithOtp(
      email: email,
      emailRedirectTo: _callbackUrl,
    );
  }

  static String get _callbackUrl => kIsWeb
      ? '${Uri.base.origin}/login-callback'
      : 'io.supabase.expensetracker://login-callback';

  @override
  Future<bool> signInWithProvider(OAuthProvider provider) =>
      _client.auth.signInWithOAuth(
        provider,
        redirectTo: _callbackUrl,
        // Google refuses to show its sign-in page inside an app's web view.
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );

  @override
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) => _client.auth.signInWithPassword(email: email, password: password);

  @override
  Future<AuthResponse> signUpWithPassword({
    required String email,
    required String password,
  }) => _client.auth.signUp(
    email: email,
    password: password,
    emailRedirectTo: _callbackUrl,
  );

  @override
  Future<void> sendPasswordReset({required String email}) =>
      _client.auth.resetPasswordForEmail(email, redirectTo: _callbackUrl);

  @override
  Future<void> updatePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));

  @override
  Future<AuthResponse> signInAnonymously() async {
    return await _client.auth.signInAnonymously();
  }

  @override
  Future<AuthResponse> verifyOtp({
    required String phone,
    required String token,
  }) async {
    return await _client.auth.verifyOTP(
      type: OtpType.sms,
      token: token,
      phone: phone,
    );
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  @override
  Future<void> deleteAccount() =>
      _client.functions.invoke('delete-account', body: {'confirm': 'DELETE'});

  @override
  User? getCurrentUser() {
    return _client.auth.currentUser;
  }

  @override
  Stream<AuthState> get authStateChanges => _client.auth.onAuthStateChange;
}
