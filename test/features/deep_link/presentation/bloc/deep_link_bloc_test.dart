import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/deep_link/presentation/bloc/deep_link_bloc.dart';
import 'package:expense_tracker/features/groups/domain/repositories/groups_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockAppLinks extends Mock implements AppLinks {}

class MockGroupsRepository extends Mock implements GroupsRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockUser extends Mock implements User {}

void main() {
  late MockAppLinks mockAppLinks;
  late MockGroupsRepository mockGroupsRepository;
  late MockAuthRepository mockAuthRepository;

  setUp(() {
    mockAppLinks = MockAppLinks();
    mockGroupsRepository = MockGroupsRepository();
    mockAuthRepository = MockAuthRepository();

    when(
      () => mockAuthRepository.authStateChanges,
    ).thenAnswer((_) => const Stream.empty());
    // Mock initial link
    when(() => mockAppLinks.getInitialLink()).thenAnswer((_) async => null);
    // Mock stream
    when(
      () => mockAppLinks.uriLinkStream,
    ).thenAnswer((_) => const Stream.empty());
  });

  group('DeepLinkBloc', () {
    test('initial state is DeepLinkInitial', () {
      final bloc = DeepLinkBloc(
        mockAppLinks,
        mockGroupsRepository,
        mockAuthRepository,
      );
      expect(bloc.state, isA<DeepLinkInitial>());
    });

    blocTest<DeepLinkBloc, DeepLinkState>(
      'ignores invalid URI in arguments',
      build: () =>
          DeepLinkBloc(mockAppLinks, mockGroupsRepository, mockAuthRepository),
      act: (bloc) => bloc.add(
        const DeepLinkStarted(args: ['io.supabase.expensetracker://host:abc']),
      ),
      expect: () =>
          [], // No state emitted because DeepLinkReceived is not added
    );

    DeepLinkBloc create() =>
        DeepLinkBloc(mockAppLinks, mockGroupsRepository, mockAuthRepository);
    final callback = Uri.parse(
      'io.supabase.expensetracker://login-callback?code=abc',
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'leaves a working sign-in link to the Supabase package',
      build: () {
        var answers = 0;
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenAnswer((_) => Right(answers++ == 0 ? null : MockUser()));
        return create();
      },
      act: (bloc) => bloc.add(DeepLinkReceived(callback)),
      expect: () => [],
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'says so when a sign-in link is refused',
      build: () {
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(const Right(null));
        when(
          () => mockAuthRepository.authStateChanges,
        ).thenAnswer((_) => Stream.error(const AuthException('expired')));
        return create();
      },
      act: (bloc) => bloc.add(DeepLinkReceived(callback)),
      expect: () => [isA<DeepLinkSignInFailed>()],
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'asks for a new password after a reset link',
      build: () {
        when(() => mockAuthRepository.authStateChanges).thenAnswer(
          (_) => Stream.value(
            const AuthState(AuthChangeEvent.passwordRecovery, null),
          ),
        );
        return create();
      },
      act: (bloc) => bloc.add(const DeepLinkStarted()),
      expect: () => [isA<DeepLinkPasswordRecovery>()],
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'requires login for join links instead of auto-creating anonymous account',
      build: () {
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(const Right(null)); // Not logged in
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(
        const DeepLinkStarted(
          args: ['io.supabase.expensetracker://join?token=123'],
        ),
      ),
      expect: () => [
        isA<DeepLinkProcessing>(),
        isA<DeepLinkError>().having(
          (e) => e.message,
          'message',
          contains('Please log in'),
        ),
      ],
      verify: (_) {
        verifyNever(() => mockAuthRepository.signInAnonymously());
      },
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'blocks anonymous users from joining groups',
      build: () {
        final mockUser = MockUser();
        when(() => mockUser.isAnonymous).thenReturn(true);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(Right(mockUser)); // Logged in anonymously
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(const DeepLinkManualEntry('123')),
      expect: () => [
        isA<DeepLinkProcessing>(),
        isA<DeepLinkError>().having(
          (e) => e.message,
          'message',
          contains('Please log in'),
        ),
      ],
      verify: (_) {
        verifyNever(() => mockGroupsRepository.acceptInvite(any()));
      },
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'accepts a valid invite, syncs groups, and emits success for authenticated users',
      build: () {
        final mockUser = MockUser();
        when(() => mockUser.isAnonymous).thenReturn(false);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(Right(mockUser));
        when(() => mockGroupsRepository.acceptInvite('123')).thenAnswer(
          (_) async =>
              const Right({'group_id': 'g1', 'group_name': 'Trip Mates'}),
        );
        when(
          () => mockGroupsRepository.syncGroups(),
        ).thenAnswer((_) async => const Right(null));
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(const DeepLinkManualEntry('123')),
      expect: () => [
        isA<DeepLinkProcessing>(),
        const DeepLinkSuccess(groupId: 'g1', groupName: 'Trip Mates'),
      ],
      verify: (_) {
        verify(() => mockGroupsRepository.acceptInvite('123')).called(1);
        verify(() => mockGroupsRepository.syncGroups()).called(1);
      },
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'emits DeepLinkError when invite token is malformed',
      build: () {
        final mockUser = MockUser();
        when(() => mockUser.isAnonymous).thenReturn(false);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(Right(mockUser));
        when(
          () => mockGroupsRepository.acceptInvite('malformed!token#'),
        ).thenAnswer(
          (_) async => const Left(ServerFailure('Invalid or expired invite')),
        );
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(const DeepLinkManualEntry('malformed!token#')),
      expect: () => [
        isA<DeepLinkProcessing>(),
        const DeepLinkError('Invalid or expired invite'),
      ],
      verify: (_) {
        verifyNever(() => mockGroupsRepository.syncGroups());
      },
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'emits DeepLinkError when invite token is expired',
      build: () {
        final mockUser = MockUser();
        when(() => mockUser.isAnonymous).thenReturn(false);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(Right(mockUser));
        when(
          () => mockGroupsRepository.acceptInvite('expired-token'),
        ).thenAnswer((_) async => const Left(ServerFailure('Invite expired')));
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(const DeepLinkManualEntry('expired-token')),
      expect: () => [
        isA<DeepLinkProcessing>(),
        const DeepLinkError('Invite expired'),
      ],
      verify: (_) {
        verifyNever(() => mockGroupsRepository.syncGroups());
      },
    );

    blocTest<DeepLinkBloc, DeepLinkState>(
      'emits DeepLinkError when invite usage limit is reached (already used)',
      build: () {
        final mockUser = MockUser();
        when(() => mockUser.isAnonymous).thenReturn(false);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(Right(mockUser));
        when(
          () => mockGroupsRepository.acceptInvite('limit-reached-token'),
        ).thenAnswer(
          (_) async => const Left(ServerFailure('Invite limit reached')),
        );
        return DeepLinkBloc(
          mockAppLinks,
          mockGroupsRepository,
          mockAuthRepository,
        );
      },
      act: (bloc) => bloc.add(const DeepLinkManualEntry('limit-reached-token')),
      expect: () => [
        isA<DeepLinkProcessing>(),
        const DeepLinkError('Invite limit reached'),
      ],
      verify: (_) {
        verifyNever(() => mockGroupsRepository.syncGroups());
      },
    );
  });
}
