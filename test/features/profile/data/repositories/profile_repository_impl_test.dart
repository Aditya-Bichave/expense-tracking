import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/features/profile/data/repositories/profile_repository_impl.dart';
import 'package:expense_tracker/features/profile/data/datasources/profile_local_data_source.dart';
import 'package:expense_tracker/features/profile/data/datasources/profile_remote_data_source.dart';
import 'package:expense_tracker/features/auth/domain/repositories/auth_repository.dart';
import 'package:expense_tracker/features/profile/data/models/profile_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockProfileLocalDataSource extends Mock
    implements ProfileLocalDataSource {}

class MockProfileRemoteDataSource extends Mock
    implements ProfileRemoteDataSource {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockUser extends Mock implements User {}

void main() {
  setUpAll(
    () => registerFallbackValue(
      const ProfileModel(
        id: 'fallback',
        fullName: '',
        currency: 'USD',
        timezone: 'UTC',
      ),
    ),
  );

  late ProfileRepositoryImpl repository;
  late MockProfileLocalDataSource mockLocalDataSource;
  late MockProfileRemoteDataSource mockRemoteDataSource;
  late MockAuthRepository mockAuthRepository;

  setUp(() {
    mockLocalDataSource = MockProfileLocalDataSource();
    mockRemoteDataSource = MockProfileRemoteDataSource();
    mockAuthRepository = MockAuthRepository();
    repository = ProfileRepositoryImpl(
      mockRemoteDataSource,
      mockLocalDataSource,
      mockAuthRepository,
    );
  });

  const tProfileModel = ProfileModel(
    id: '123',
    fullName: 'Test User',
    currency: 'USD',
    timezone: 'UTC',
  );

  group('getProfile', () {
    test(
      'should return cached profile if available and forceRefresh is false',
      () async {
        // arrange
        when(
          () => mockLocalDataSource.getLastProfile(),
        ).thenAnswer((_) async => tProfileModel);
        when(
          () => mockAuthRepository.getCurrentUser(),
        ).thenReturn(const Right(null));
        // act
        final result = await repository.getProfile(forceRefresh: false);
        // assert
        verify(() => mockLocalDataSource.getLastProfile());
        verifyZeroInteractions(mockRemoteDataSource);
        expect(result, equals(const Right(tProfileModel)));
      },
    );

    test("does not return another account's cached profile", () async {
      when(
        () => mockLocalDataSource.getLastProfile(),
      ).thenAnswer((_) async => tProfileModel);
      when(
        () => mockLocalDataSource.cacheProfile(any()),
      ).thenAnswer((_) async {});
      final other = MockUser();
      when(() => other.id).thenReturn('456');
      when(() => mockAuthRepository.getCurrentUser()).thenReturn(Right(other));
      const theirs = ProfileModel(
        id: '456',
        fullName: 'Someone Else',
        currency: 'USD',
        timezone: 'UTC',
      );
      when(
        () => mockRemoteDataSource.getProfile('456'),
      ).thenAnswer((_) async => theirs);

      final result = await repository.getProfile(forceRefresh: false);

      expect(result, equals(const Right(theirs)));
    });

    test('should fetch from remote if cache is empty', () async {
      // arrange
      when(
        () => mockLocalDataSource.getLastProfile(),
      ).thenAnswer((_) async => null);
      final mockUser = MockUser();
      when(() => mockUser.id).thenReturn('123');
      when(
        () => mockAuthRepository.getCurrentUser(),
      ).thenReturn(Right(mockUser));
      when(
        () => mockRemoteDataSource.getProfile('123'),
      ).thenAnswer((_) async => tProfileModel);
      when(
        () => mockLocalDataSource.cacheProfile(tProfileModel),
      ).thenAnswer((_) async => {});

      // act
      final result = await repository.getProfile(forceRefresh: false);

      // assert
      verify(() => mockLocalDataSource.getLastProfile());
      verify(() => mockRemoteDataSource.getProfile('123'));
      verify(() => mockLocalDataSource.cacheProfile(tProfileModel));
      expect(result, equals(const Right(tProfileModel)));
    });
  });
}
