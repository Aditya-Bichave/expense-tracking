import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:expense_tracker/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:expense_tracker/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:expense_tracker/core/services/secure_storage_service.dart';
import 'package:expense_tracker/core/di/service_locator.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/features/profile/domain/repositories/profile_repository.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

class MockDataManagementRepository extends Mock
    implements DataManagementRepository {}

class MockSecureStorageService extends Mock implements SecureStorageService {}

class MockProfileRepository extends Mock implements ProfileRepository {}

class MockAuthResponse extends Mock implements AuthResponse {}

class MockUser extends Mock implements User {}

void main() {
  late MockAuthRemoteDataSource mockRemoteDataSource;
  late MockDataManagementRepository mockDataManagement;
  late MockSecureStorageService mockSecureStorage;
  late MockProfileRepository mockProfiles;
  late AuthRepositoryImpl repository;

  setUp(() {
    mockRemoteDataSource = MockAuthRemoteDataSource();
    mockDataManagement = MockDataManagementRepository();
    mockSecureStorage = MockSecureStorageService();
    mockProfiles = MockProfileRepository();
    when(
      () => mockProfiles.clearProfileCache(),
    ).thenAnswer((_) async => const Right(null));

    // Setup service locator mocks for the ones used directly via sl
    sl.allowReassignment = true;
    sl.registerFactory<DataManagementRepository>(() => mockDataManagement);
    sl.registerFactory<SecureStorageService>(() => mockSecureStorage);
    sl.registerFactory<ProfileRepository>(() => mockProfiles);

    repository = AuthRepositoryImpl(mockRemoteDataSource);
  });

  tearDown(() async {
    await sl.reset();
  });

  group('signInWithOtp', () {
    const tPhone = '1234567890';

    test('should return Right(null) when call is successful', () async {
      when(
        () => mockRemoteDataSource.signInWithOtp(phone: any(named: 'phone')),
      ).thenAnswer((_) async => Future<void>.value());

      final result = await repository.signInWithOtp(tPhone);

      expect(result, const Right(null));
      verify(() => mockRemoteDataSource.signInWithOtp(phone: tPhone)).called(1);
    });

    test(
      'should return Left(ServerFailure) when call throws exception',
      () async {
        when(
          () => mockRemoteDataSource.signInWithOtp(phone: any(named: 'phone')),
        ).thenThrow(Exception('error'));

        final result = await repository.signInWithOtp(tPhone);

        expect(result, isA<Left<Failure, void>>());
        result.fold((l) {
          expect(l, isA<ServerFailure>());
          expect(l.message, 'Something went wrong. Please try again.');
        }, (r) => fail('Expected Left'));
      },
    );
  });

  group('signInWithMagicLink', () {
    const tEmail = 'test@example.com';

    test('should return Right(null) when call is successful', () async {
      when(
        () => mockRemoteDataSource.signInWithMagicLink(
          email: any(named: 'email'),
        ),
      ).thenAnswer((_) async => Future<void>.value());

      final result = await repository.signInWithMagicLink(tEmail);

      expect(result, const Right(null));
      verify(
        () => mockRemoteDataSource.signInWithMagicLink(email: tEmail),
      ).called(1);
    });

    test(
      'should return Left(ServerFailure) when call throws exception',
      () async {
        when(
          () => mockRemoteDataSource.signInWithMagicLink(
            email: any(named: 'email'),
          ),
        ).thenThrow(Exception('error'));

        final result = await repository.signInWithMagicLink(tEmail);

        expect(result, isA<Left<Failure, void>>());
        result.fold((l) {
          expect(l, isA<ServerFailure>());
          expect(l.message, 'Something went wrong. Please try again.');
        }, (r) => fail('Expected Left'));
      },
    );
  });

  group('signInAnonymously', () {
    test('should return Right(AuthResponse) when call is successful', () async {
      final tResponse = MockAuthResponse();
      when(
        () => mockRemoteDataSource.signInAnonymously(),
      ).thenAnswer((_) async => tResponse);

      final result = await repository.signInAnonymously();

      expect(result, Right(tResponse));
      verify(() => mockRemoteDataSource.signInAnonymously()).called(1);
    });

    test(
      'should return Left(ServerFailure) when call throws exception',
      () async {
        when(
          () => mockRemoteDataSource.signInAnonymously(),
        ).thenThrow(Exception('error'));

        final result = await repository.signInAnonymously();

        expect(result, isA<Left<Failure, AuthResponse>>());
        result.fold((l) {
          expect(l, isA<ServerFailure>());
          expect(l.message, 'Something went wrong. Please try again.');
        }, (r) => fail('Expected Left'));
      },
    );
  });

  group('verifyOtp', () {
    const tPhone = '1234567890';
    const tToken = '123456';

    test('should return Right(AuthResponse) when call is successful', () async {
      final tResponse = MockAuthResponse();
      when(
        () => mockRemoteDataSource.verifyOtp(
          phone: any(named: 'phone'),
          token: any(named: 'token'),
        ),
      ).thenAnswer((_) async => tResponse);

      final result = await repository.verifyOtp(phone: tPhone, token: tToken);

      expect(result, Right(tResponse));
      verify(
        () => mockRemoteDataSource.verifyOtp(phone: tPhone, token: tToken),
      ).called(1);
    });

    test(
      'should return Left(ServerFailure) when call throws exception',
      () async {
        when(
          () => mockRemoteDataSource.verifyOtp(
            phone: any(named: 'phone'),
            token: any(named: 'token'),
          ),
        ).thenThrow(Exception('error'));

        final result = await repository.verifyOtp(phone: tPhone, token: tToken);

        expect(result, isA<Left<Failure, AuthResponse>>());
        result.fold((l) {
          expect(l, isA<ServerFailure>());
          expect(l.message, 'Something went wrong. Please try again.');
        }, (r) => fail('Expected Left'));
      },
    );
  });

  group('signOut', () {
    test(
      'should return Right(null) when call is successful and clear data',
      () async {
        when(
          () => mockRemoteDataSource.signOut(),
        ).thenAnswer((_) async => Future<void>.value());
        when(
          () => mockDataManagement.clearAllData(),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockSecureStorage.clearUserCredentials(),
        ).thenAnswer((_) async => Future<void>.value());

        final result = await repository.signOut();

        expect(result, const Right(null));
        verify(() => mockRemoteDataSource.signOut()).called(1);
        verify(() => mockDataManagement.clearAllData()).called(1);
        verify(() => mockSecureStorage.clearUserCredentials()).called(1);
      },
    );

    test('tells the screens that what they show is gone', () async {
      var cleared = false;
      final changes = StreamController<DataChangedEvent>.broadcast(sync: true);
      addTearDown(changes.close);
      sl.registerSingleton<StreamController<DataChangedEvent>>(
        changes,
        instanceName: 'dataChangeController',
      );
      when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});
      when(() => mockDataManagement.clearAllData()).thenAnswer((_) async {
        cleared = true;
        return const Right(null);
      });
      when(
        () => mockSecureStorage.clearUserCredentials(),
      ).thenAnswer((_) async {});

      final seen = <DataChangedEvent>[];
      changes.stream.listen((event) {
        // Whoever reads again on this event must find nothing.
        expect(cleared, isTrue);
        seen.add(event);
      });
      await repository.signOut();

      expect(seen.first.type, DataChangeType.system);
      expect(seen.first.reason, DataChangeReason.reset);
      expect(seen.map((event) => event.type), contains(DataChangeType.account));
    });

    test(
      'should ignore data clearing exceptions and still return Right(null)',
      () async {
        when(
          () => mockRemoteDataSource.signOut(),
        ).thenAnswer((_) async => Future<void>.value());
        when(
          () => mockDataManagement.clearAllData(),
        ).thenThrow(Exception('Data clearing failed'));
        when(
          () => mockSecureStorage.clearUserCredentials(),
        ).thenThrow(Exception('Storage clearing failed'));

        final result = await repository.signOut();

        expect(result, const Right(null));
        verify(() => mockRemoteDataSource.signOut()).called(1);
        verify(() => mockDataManagement.clearAllData()).called(1);
        verify(() => mockSecureStorage.clearUserCredentials()).called(1);
      },
    );

    test('fails and keeps local data if the session is still there', () async {
      when(() => mockRemoteDataSource.signOut()).thenThrow(Exception('error'));
      when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(MockUser());

      final result = await repository.signOut();

      expect(result, isA<Left<Failure, void>>());
      verifyNever(() => mockDataManagement.clearAllData());
    });

    test('offline logout still clears the data on the device', () async {
      when(() => mockRemoteDataSource.signOut()).thenThrow(Exception('error'));
      when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(null);
      when(
        () => mockDataManagement.clearAllData(),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => mockSecureStorage.clearUserCredentials(),
      ).thenAnswer((_) async {});

      final result = await repository.signOut();

      expect(result, const Right<Failure, void>(null));
      verify(() => mockDataManagement.clearAllData()).called(1);
      verify(() => mockProfiles.clearProfileCache()).called(1);
      verify(() => mockSecureStorage.clearUserCredentials()).called(1);
    });

    test('never deletes the database encryption key', () async {
      when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});
      when(
        () => mockDataManagement.clearAllData(),
      ).thenAnswer((_) async => const Left(CacheFailure('locked')));
      when(
        () => mockSecureStorage.clearUserCredentials(),
      ).thenAnswer((_) async {});

      await repository.signOut();

      verifyNever(() => mockSecureStorage.clearAll());
    });
  });

  group('getCurrentUser', () {
    test('should return Right(User) when remote data source returns user', () {
      final tUser = MockUser();
      when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(tUser);

      final result = repository.getCurrentUser();

      expect(result, Right(tUser));
      verify(() => mockRemoteDataSource.getCurrentUser()).called(1);
    });

    test('should return Right(null) when remote data source returns null', () {
      when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(null);

      final result = repository.getCurrentUser();

      expect(result, const Right(null));
      verify(() => mockRemoteDataSource.getCurrentUser()).called(1);
    });

    test(
      'should return Left(CacheFailure) when remote data source throws exception',
      () {
        when(
          () => mockRemoteDataSource.getCurrentUser(),
        ).thenThrow(Exception('error'));

        final result = repository.getCurrentUser();

        expect(result, isA<Left<Failure, User?>>());
        result.fold((l) {
          expect(l, isA<CacheFailure>());
          expect(l.message, 'Exception: error');
        }, (r) => fail('Expected Left'));
      },
    );
  });

  group('authStateChanges', () {
    test('should return the stream from remote data source', () {
      final stream = Stream<AuthState>.empty();
      when(
        () => mockRemoteDataSource.authStateChanges,
      ).thenAnswer((_) => stream);

      final result = repository.authStateChanges;

      expect(result, stream);
      verify(() => mockRemoteDataSource.authStateChanges).called(1);
    });
  });

  group('other ways in', () {
    test('passes each request on and returns its answer', () async {
      final response = MockAuthResponse();
      when(
        () => mockRemoteDataSource.signInWithPassword(
          email: 'a@b.co',
          password: 'pw',
        ),
      ).thenAnswer((_) async => response);
      when(
        () => mockRemoteDataSource.signUpWithPassword(
          email: 'a@b.co',
          password: 'pw',
        ),
      ).thenAnswer((_) async => response);
      when(
        () => mockRemoteDataSource.sendPasswordReset(email: 'a@b.co'),
      ).thenAnswer((_) async {});
      when(
        () => mockRemoteDataSource.updatePassword('pw'),
      ).thenAnswer((_) async {});

      expect(
        await repository.signInWithPassword('a@b.co', 'pw'),
        Right<Failure, AuthResponse>(response),
      );
      expect(
        await repository.signUpWithPassword('a@b.co', 'pw'),
        Right<Failure, AuthResponse>(response),
      );
      expect((await repository.sendPasswordReset('a@b.co')).isRight(), isTrue);
      expect((await repository.updatePassword('pw')).isRight(), isTrue);
    });

    test('a provider page that does not open is a failure', () async {
      when(
        () => mockRemoteDataSource.signInWithProvider(OAuthProvider.google),
      ).thenAnswer((_) async => true);
      when(
        () => mockRemoteDataSource.signInWithProvider(OAuthProvider.apple),
      ).thenAnswer((_) async => false);
      expect(
        (await repository.signInWithProvider(OAuthProvider.google)).isRight(),
        isTrue,
      );
      expect(
        (await repository.signInWithProvider(OAuthProvider.apple)).isLeft(),
        isTrue,
      );
    });
  });

  group('deleteAccount', () {
    setUp(() {
      when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});
      when(
        () => mockDataManagement.clearAllData(),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => mockSecureStorage.clearUserCredentials(),
      ).thenAnswer((_) async {});
    });

    test('erases the device once the account is gone', () async {
      when(() => mockRemoteDataSource.deleteAccount()).thenAnswer((_) async {});
      expect((await repository.deleteAccount()).isRight(), isTrue);
      verify(() => mockRemoteDataSource.signOut()).called(1);
      verify(() => mockDataManagement.clearAllData()).called(1);
    });

    test('keeps everything if the server refuses', () async {
      when(() => mockRemoteDataSource.deleteAccount()).thenThrow(Exception());
      expect((await repository.deleteAccount()).isLeft(), isTrue);
      verifyNever(() => mockRemoteDataSource.signOut());
      verifyNever(() => mockDataManagement.clearAllData());
    });
  });
}
