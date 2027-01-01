import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_event.dart';
import 'package:expense_tracker/features/auth/presentation/bloc/auth_state.dart';
import 'package:expense_tracker/features/auth/domain/usecases/login_with_magic_link_usecase.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:expense_tracker/features/auth/domain/usecases/login_with_otp_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/verify_otp_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/logout_usecase.dart';
import 'package:expense_tracker/features/auth/domain/usecases/get_current_user_usecase.dart';
import 'package:expense_tracker/core/services/notification_service.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockLoginWithMagicLinkUseCase extends Mock
    implements LoginWithMagicLinkUseCase {}

class MockLoginWithOtpUseCase extends Mock implements LoginWithOtpUseCase {}

class MockVerifyOtpUseCase extends Mock implements VerifyOtpUseCase {}

class MockLogoutUseCase extends Mock implements LogoutUseCase {}

class MockGetCurrentUserUseCase extends Mock implements GetCurrentUserUseCase {}

class MockNotificationService extends Mock implements NotificationService {}

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late MockLoginWithMagicLinkUseCase mockMagicLink;
  late MockLoginWithOtpUseCase mockLoginOtp;
  late MockVerifyOtpUseCase mockVerifyOtp;
  late MockLogoutUseCase mockLogout;
  late MockGetCurrentUserUseCase mockGetCurrentUser;
  late MockNotificationService mockNotificationService;
  late MockAuthRepository mockRepository;
  late AuthBloc bloc;

  final tUser = User(
    id: 'user_id',
    appMetadata: {},
    userMetadata: {},
    aud: 'authenticated',
    createdAt: DateTime.now().toIso8601String(),
  );

  setUp(() {
    mockMagicLink = MockLoginWithMagicLinkUseCase();
    mockLoginOtp = MockLoginWithOtpUseCase();
    mockVerifyOtp = MockVerifyOtpUseCase();
    mockLogout = MockLogoutUseCase();
    mockGetCurrentUser = MockGetCurrentUserUseCase();
    mockNotificationService = MockNotificationService();
    mockRepository = MockAuthRepository();

    bloc = AuthBloc(
      mockLoginOtp,
      mockMagicLink,
      mockVerifyOtp,
      mockLogout,
      mockGetCurrentUser,
      mockNotificationService,
      mockRepository,
    );
    when(
      () => mockNotificationService.syncDeviceToken(),
    ).thenAnswer((_) async {});
    when(
      () => mockNotificationService.deleteDeviceToken(),
    ).thenAnswer((_) async {});
  });

  tearDown(() async {
    await bloc.close();
  });

  group('AuthBloc', () {
    test('initial state is AuthInitial', () {
      expect(bloc.state, isA<AuthInitial>());
    });

    test('AuthCheckStatus emits AuthAuthenticated when user exists', () async {
      when(() => mockGetCurrentUser()).thenReturn(Right(tUser));

      final future = expectLater(
        bloc.stream,
        emitsInOrder([AuthAuthenticated(tUser)]),
      );

      bloc.add(AuthCheckStatus());
      await future;

      if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
        verify(() => mockNotificationService.syncDeviceToken()).called(1);
      } else {
        verifyNever(() => mockNotificationService.syncDeviceToken());
      }
    });

    test(
      'AuthCheckStatus emits AuthUnauthenticated when user is null',
      () async {
        when(() => mockGetCurrentUser()).thenReturn(const Right(null));

        final future = expectLater(
          bloc.stream,
          emitsInOrder([isA<AuthUnauthenticated>()]),
        );

        bloc.add(AuthCheckStatus());
        await future;
      },
    );

    test('AuthCheckStatus emits AuthUnauthenticated on failure', () async {
      when(
        () => mockGetCurrentUser(),
      ).thenReturn(const Left(ServerFailure('error')));

      final future = expectLater(
        bloc.stream,
        emitsInOrder([isA<AuthUnauthenticated>()]),
      );

      bloc.add(AuthCheckStatus());
      await future;
      verifyNever(() => mockNotificationService.syncDeviceToken());
    });

    test(
      'AuthLoginWithMagicLinkRequested emits loading then sent on right',
      () async {
        when(
          () => mockMagicLink(any()),
        ).thenAnswer((_) async => const Right(null));

        bloc.add(const AuthLoginWithMagicLinkRequested('test@test.com'));

        await expectLater(
          bloc.stream,
          emitsInOrder([
            isA<AuthLoading>(),
            isA<AuthMagicLinkSent>().having(
              (s) => s.email,
              'email',
              'test@test.com',
            ),
          ]),
        );

        verify(() => mockMagicLink('test@test.com')).called(1);
      },
    );

    test('AuthLoginWithMagicLinkRequested emits error on left', () async {
      when(
        () => mockMagicLink(any()),
      ).thenAnswer((_) async => const Left(ServerFailure('error')));

      bloc.add(const AuthLoginWithMagicLinkRequested('test@test.com'));

      await expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthError>().having((s) => s.message, 'message', 'error'),
        ]),
      );
      verifyNever(() => mockNotificationService.syncDeviceToken());
    });

    test('AuthLoginRequested emits loading then sent on right', () async {
      when(
        () => mockLoginOtp(any()),
      ).thenAnswer((_) async => const Right(null));

      bloc.add(const AuthLoginRequested('123'));

      await expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthOtpSent>().having((s) => s.phone, 'phone', '123'),
        ]),
      );

      verify(() => mockLoginOtp('123')).called(1);
    });

    test('AuthLoginRequested emits error on left', () async {
      when(
        () => mockLoginOtp(any()),
      ).thenAnswer((_) async => const Left(ServerFailure('error')));

      bloc.add(const AuthLoginRequested('123'));

      await expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthError>().having((s) => s.message, 'message', 'error'),
        ]),
      );
      verifyNever(() => mockNotificationService.syncDeviceToken());
    });

    test(
      'AuthVerifyOtpRequested emits loading then success when user is returned',
      () async {
        final tAuthResponse = AuthResponse(user: tUser, session: null);
        when(
          () => mockVerifyOtp(
            phone: any(named: 'phone'),
            token: any(named: 'token'),
          ),
        ).thenAnswer((_) async => Right(tAuthResponse));

        bloc.add(const AuthVerifyOtpRequested('123', '456'));

        await expectLater(
          bloc.stream,
          emitsInOrder([isA<AuthLoading>(), AuthAuthenticated(tUser)]),
        );

        verify(() => mockVerifyOtp(phone: '123', token: '456')).called(1);

        if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
          verify(() => mockNotificationService.syncDeviceToken()).called(1);
        } else {
          verifyNever(() => mockNotificationService.syncDeviceToken());
        }
      },
    );

    test(
      'AuthVerifyOtpRequested emits error when user is null in response',
      () async {
        final tAuthResponse = AuthResponse(user: null, session: null);
        when(
          () => mockVerifyOtp(
            phone: any(named: 'phone'),
            token: any(named: 'token'),
          ),
        ).thenAnswer((_) async => Right(tAuthResponse));

        bloc.add(const AuthVerifyOtpRequested('123', '456'));

        await expectLater(
          bloc.stream,
          emitsInOrder([
            isA<AuthLoading>(),
            isA<AuthError>().having(
              (s) => s.message,
              'message',
              'Login failed: No user returned',
            ),
          ]),
        );
        verifyNever(() => mockNotificationService.syncDeviceToken());
      },
    );

    test('AuthVerifyOtpRequested emits error on left', () async {
      when(
        () => mockVerifyOtp(
          phone: any(named: 'phone'),
          token: any(named: 'token'),
        ),
      ).thenAnswer((_) async => const Left(ServerFailure('error')));

      bloc.add(const AuthVerifyOtpRequested('123', '456'));

      await expectLater(
        bloc.stream,
        emitsInOrder([
          isA<AuthLoading>(),
          isA<AuthError>().having((s) => s.message, 'message', 'error'),
        ]),
      );
    });

    test('AuthLogoutRequested emits loading then unauthenticated', () async {
      when(() => mockLogout()).thenAnswer((_) async => const Right(null));

      bloc.add(AuthLogoutRequested());

      await expectLater(
        bloc.stream,
        emitsInOrder([isA<AuthLoading>(), isA<AuthUnauthenticated>()]),
      );

      verify(() => mockLogout()).called(1);
      if (kIsWeb || Platform.isAndroid || Platform.isIOS) {
        verify(() => mockNotificationService.deleteDeviceToken()).called(1);
      } else {
        verifyNever(() => mockNotificationService.deleteDeviceToken());
      }
    });

    group('other ways in', () {
      AuthResponse signedIn() => AuthResponse(
        session: Session(accessToken: 'x', tokenType: 'bearer', user: tUser),
      );

      Future<void> expectStates(AuthEvent event, List<Matcher> states) async {
        final done = expectLater(
          bloc.stream,
          emitsInOrder([isA<AuthLoading>(), ...states]),
        );
        bloc.add(event);
        await done;
      }

      test('a provider page is opened, or the reason is shown', () async {
        when(
          () => mockRepository.signInWithProvider(OAuthProvider.google),
        ).thenAnswer((_) async => const Right(null));
        await expectStates(const AuthProviderRequested(OAuthProvider.google), [
          isA<AuthWaitingForProvider>(),
        ]);
        when(
          () => mockRepository.signInWithProvider(OAuthProvider.apple),
        ).thenAnswer((_) async => const Left(ServerFailure('closed')));
        await expectStates(const AuthProviderRequested(OAuthProvider.apple), [
          isA<AuthError>().having((s) => s.message, 'message', 'closed'),
        ]);
      });

      test('a password signs in', () async {
        when(
          () => mockRepository.signInWithPassword('a@b.co', 'pw'),
        ).thenAnswer((_) async => Right(signedIn()));
        await expectStates(const AuthPasswordSubmitted('a@b.co', 'pw'), [
          isA<AuthAuthenticated>(),
        ]);
      });

      test('a new account waits until its address is confirmed', () async {
        when(
          () => mockRepository.signUpWithPassword('a@b.co', 'password'),
        ).thenAnswer((_) async => Right(AuthResponse(user: tUser)));
        await expectStates(
          const AuthPasswordSubmitted(
            'a@b.co',
            'password',
            createAccount: true,
          ),
          [isA<AuthConfirmationSent>()],
        );
      });

      test('a password can be reset and changed', () async {
        when(
          () => mockRepository.sendPasswordReset('a@b.co'),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockRepository.updatePassword('password'),
        ).thenAnswer((_) async => const Right(null));
        await expectStates(const AuthPasswordResetRequested('a@b.co'), [
          isA<AuthPasswordResetSent>(),
        ]);
        await expectStates(const AuthPasswordChanged('password'), [
          isA<AuthPasswordUpdated>(),
        ]);
      });

      test('a password never shows up in the log', () {
        const secret = 'hunter2hunter2';
        expect(
          '${const AuthPasswordSubmitted('a@b.co', secret)}'
          '${const AuthPasswordChanged(secret)}',
          isNot(contains(secret)),
        );
      });

      test('a failed logout or deletion is not reported as done', () async {
        when(
          () => mockLogout(),
        ).thenAnswer((_) async => const Left(ServerFailure('still in')));
        await expectStates(AuthLogoutRequested(), [isA<AuthError>()]);
        when(
          () => mockRepository.deleteAccount(),
        ).thenAnswer((_) async => const Left(ServerFailure('no')));
        await expectStates(const AuthAccountDeletionRequested(), [
          isA<AuthError>(),
        ]);
        when(
          () => mockRepository.deleteAccount(),
        ).thenAnswer((_) async => const Right(null));
        await expectStates(const AuthAccountDeletionRequested(), [
          isA<AuthUnauthenticated>(),
        ]);
      });
    });
  });
}
