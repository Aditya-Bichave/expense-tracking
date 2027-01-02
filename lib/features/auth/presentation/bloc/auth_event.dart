import 'package:equatable/equatable.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

abstract class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => [];
}

class AuthLoginRequested extends AuthEvent {
  final String phone;

  const AuthLoginRequested(this.phone);

  @override
  List<Object?> get props => [phone];
}

class AuthVerifyOtpRequested extends AuthEvent {
  final String phone;
  final String token;

  const AuthVerifyOtpRequested(this.phone, this.token);

  @override
  List<Object?> get props => [phone, token];
}

class AuthProviderRequested extends AuthEvent {
  final OAuthProvider provider;

  const AuthProviderRequested(this.provider);

  @override
  List<Object?> get props => [provider];
}

class AuthPasswordSubmitted extends AuthEvent {
  final String email;
  final String password;
  final bool createAccount;

  const AuthPasswordSubmitted(
    this.email,
    this.password, {
    this.createAccount = false,
  });

  @override
  List<Object?> get props => [email, password, createAccount];

  // Blocs log their events, and a password must not end up there.
  @override
  bool get stringify => false;
}

class AuthPasswordResetRequested extends AuthEvent {
  final String email;

  const AuthPasswordResetRequested(this.email);

  @override
  List<Object?> get props => [email];
}

class AuthPasswordChanged extends AuthEvent {
  final String password;

  const AuthPasswordChanged(this.password);

  @override
  List<Object?> get props => [password];

  @override
  bool get stringify => false;
}

class AuthAccountDeletionRequested extends AuthEvent {
  const AuthAccountDeletionRequested();
}

class AuthLogoutRequested extends AuthEvent {}

class AuthCheckStatus extends AuthEvent {}

class AuthLoginWithMagicLinkRequested extends AuthEvent {
  final String email;

  const AuthLoginWithMagicLinkRequested(this.email);

  @override
  List<Object?> get props => [email];
}
