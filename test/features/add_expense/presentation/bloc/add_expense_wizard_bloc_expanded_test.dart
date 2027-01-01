import 'dart:async';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/features/accounts/domain/entities/asset_account.dart';
import 'package:expense_tracker/features/accounts/domain/repositories/asset_account_repository.dart';
import 'package:expense_tracker/features/expenses/domain/entities/expense.dart';
import 'package:expense_tracker/features/expenses/domain/usecases/add_expense.dart';
import 'dart:io';
import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/services/image_compression_service.dart';
import 'package:expense_tracker/features/add_expense/domain/logic/split_preview_engine.dart';
import 'package:expense_tracker/features/add_expense/domain/repositories/add_expense_repository.dart';
import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_bloc.dart';
import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_event.dart';
import 'package:expense_tracker/features/add_expense/presentation/bloc/add_expense_wizard_state.dart';
import 'package:expense_tracker/features/add_expense/domain/models/add_expense_enums.dart';
import 'package:expense_tracker/features/groups/domain/repositories/groups_repository.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_entity.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_member.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_role.dart';
import 'package:expense_tracker/features/groups/domain/entities/group_type.dart';
import 'package:expense_tracker/features/categories/domain/entities/category.dart';
import 'package:expense_tracker/features/categories/domain/entities/category_type.dart';
import 'package:expense_tracker/features/profile/data/models/profile_model.dart';
import 'package:expense_tracker/features/add_expense/domain/models/payer_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';

class MockAddExpenseRepository extends Mock implements AddExpenseRepository {}

class MockGroupsRepository extends Mock implements GroupsRepository {}

class MockSplitPreviewEngine extends Mock implements SplitPreviewEngine {}

class MockImageCompressionService extends Mock
    implements ImageCompressionService {}

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockSupabaseStorage extends Mock implements SupabaseStorageClient {}

class MockStorageFileApi extends Mock implements StorageFileApi {}

class MockBox<T> extends Mock implements Box<T> {}

class MockUuid extends Mock implements Uuid {}

class MockXFile extends Mock implements XFile {}

class FakeAddExpenseWizardState extends Fake implements AddExpenseWizardState {}

class MockAddExpenseUseCase extends Mock implements AddExpenseUseCase {}

class MockAssetAccountRepository extends Mock
    implements AssetAccountRepository {}

void main() {
  final addPersonal = MockAddExpenseUseCase();
  final accounts = MockAssetAccountRepository();
  final tPersonal = Expense(
    id: 'e',
    title: 'Coffee',
    amount: 50,
    date: DateTime(2026),
    accountId: 'cash',
  );

  late AddExpenseWizardBloc bloc;
  late MockAddExpenseRepository repository;
  late MockGroupsRepository groupsRepository;
  late MockSplitPreviewEngine splitEngine;
  late MockImageCompressionService imageCompressionService;
  late MockSupabaseClient supabase;
  late MockSupabaseStorage supabaseStorage;
  late MockStorageFileApi storageFileApi;
  late MockBox<ProfileModel> profileBox;
  late MockUuid uuid;

  const currentUserId = 'user-1';

  final testGroup = GroupEntity(
    id: 'group-1',
    name: 'Flatmates',
    type: GroupType.home,
    currency: 'USD',
    createdBy: 'user-1',
    createdAt: DateTime.now(),
    updatedAt: DateTime.now(),
  );

  final testMembers = [
    GroupMember(
      id: 'm1',
      groupId: 'group-1',
      userId: 'user-1',
      role: GroupRole.admin,
      joinedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
    GroupMember(
      id: 'm2',
      groupId: 'group-1',
      userId: 'user-2',
      role: GroupRole.member,
      joinedAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ),
  ];

  const testCategory = Category(
    id: 'cat-1',
    name: 'Food',
    iconName: 'fastfood',
    colorHex: '#FF0000',
    type: CategoryType.expense,
    isCustom: true,
  );

  setUpAll(() {
    registerFallbackValue(FakeAddExpenseWizardState());
    registerFallbackValue(const FileOptions());
    registerFallbackValue(File(''));
  });

  setUp(() {
    registerFallbackValue(AddExpenseParams(tPersonal));
    when(() => addPersonal(any())).thenAnswer((_) async => Right(tPersonal));
    when(() => accounts.getAssetAccounts()).thenAnswer(
      (_) async => const Right([
        AssetAccount(
          id: 'cash',
          name: 'Cash',
          type: AssetType.cash,
          currentBalance: 0,
        ),
      ]),
    );
    repository = MockAddExpenseRepository();
    groupsRepository = MockGroupsRepository();
    splitEngine = MockSplitPreviewEngine();
    imageCompressionService = MockImageCompressionService();
    supabase = MockSupabaseClient();
    supabaseStorage = MockSupabaseStorage();
    storageFileApi = MockStorageFileApi();
    profileBox = MockBox<ProfileModel>();
    uuid = MockUuid();

    when(() => supabase.storage).thenReturn(supabaseStorage);
    when(() => supabaseStorage.from(any())).thenReturn(storageFileApi);

    when(() => uuid.v4()).thenReturn('test-uuid');
    when(() => profileBox.get(currentUserId)).thenReturn(
      ProfileModel(
        id: currentUserId,
        email: 'test@example.com',
        fullName: 'Test User',
        currency: 'USD',
        timezone: 'UTC',
      ),
    );

    bloc = AddExpenseWizardBloc(
      repository: repository,
      groupsRepository: groupsRepository,
      currentUserId: currentUserId,
      splitEngine: splitEngine,
      imageCompressionService: imageCompressionService,
      supabase: supabase,
      profileBox: profileBox,
      addExpense: addPersonal,
      accountRepository: accounts,
      uuid: uuid,
    );
  });

  tearDown(() {
    bloc.close();
  });

  group('AddExpenseWizardBloc Expansion', () {
    test('initial state is correct', () {
      expect(bloc.state.status, FormStatus.initial);
      expect(bloc.state.currentUserId, currentUserId);
      expect(bloc.state.amountTotal, 0.0);
    });

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'DescriptionChanged updates description',
      build: () => bloc,
      act: (bloc) => bloc.add(const DescriptionChanged('Lunch')),
      expect: () => [
        isA<AddExpenseWizardState>().having(
          (s) => s.description,
          'description',
          'Lunch',
        ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'CategorySelected updates category',
      build: () => bloc,
      act: (bloc) => bloc.add(const CategorySelected(testCategory)),
      expect: () => [
        isA<AddExpenseWizardState>()
            .having((s) => s.categoryId, 'categoryId', 'cat-1')
            .having(
              (s) => s.selectedCategory,
              'selectedCategory',
              testCategory,
            ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'DateChanged updates the day and keeps the time',
      build: () => bloc,
      seed: () => AddExpenseWizardState(
        expenseDate: DateTime(2023, 10, 12, 18, 30),
        transactionId: 't',
      ),
      act: (bloc) {
        final date = DateTime(2023, 10, 10);
        bloc.add(DateChanged(date));
      },
      expect: () => [
        isA<AddExpenseWizardState>().having(
          (s) => s.expenseDate,
          'expenseDate',
          DateTime(2023, 10, 10, 18, 30),
        ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'ReceiptSelected updates receiptLocalPath and uploads to cloud',
      build: () {
        final mockXFile = MockXFile();
        when(() => mockXFile.path).thenReturn('/compressed/path.jpg');
        when(
          () => imageCompressionService.compressImage(any()),
        ).thenAnswer((_) async => mockXFile);
        when(
          () => storageFileApi.upload(
            any(),
            any(),
            fileOptions: any(named: 'fileOptions'),
          ),
        ).thenAnswer((_) async => '');
        return bloc;
      },
      act: (bloc) => bloc.add(const ReceiptSelected('/path/to/image.jpg')),
      expect: () => [
        isA<AddExpenseWizardState>()
            .having(
              (s) => s.receiptLocalPath,
              'localPath',
              '/path/to/image.jpg',
            )
            .having((s) => s.isUploadingReceipt, 'isUploading', true),
        isA<AddExpenseWizardState>()
            .having((s) => s.isUploadingReceipt, 'isUploading', false)
            .having(
              (s) => s.receiptCloudUrl,
              // The bucket is private, so a path is kept instead of a URL.
              'cloudUrl',
              allOf(endsWith('.jpg'), isNot(startsWith('http'))),
            ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'SplitModeChanged updates splitMode and recalculated splits',
      build: () => bloc,
      act: (bloc) => bloc.add(const SplitModeChanged(SplitMode.percent)),
      expect: () => [
        isA<AddExpenseWizardState>().having(
          (s) => s.splitMode,
          'splitMode',
          SplitMode.percent,
        ),
        isA<AddExpenseWizardState>()
            .having((s) => s.splitMode, 'splitMode', SplitMode.percent)
            .having((s) => s.isSplitValid, 'isValid', false),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'SinglePayerSelected updates payers',
      build: () {
        when(
          () => groupsRepository.getGroupMembers(any()),
        ).thenAnswer((_) async => Right(testMembers));
        return bloc;
      },
      act: (bloc) async {
        bloc.add(GroupSelected(testGroup));
        await Future.delayed(const Duration(milliseconds: 50));
        bloc.add(const SinglePayerSelected('user-2'));
      },
      skip: 3,
      expect: () => [
        isA<AddExpenseWizardState>()
            .having((s) => s.payers.length, 'payers length', 1)
            .having((s) => s.payers[0].userId, 'payer userId', 'user-2'),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'SubmitExpense fails with repository error',
      build: () {
        when(() => addPersonal(any())).thenThrow(Exception('Failed to create'));
        return bloc;
      },
      seed: () => AddExpenseWizardState(
        expenseDate: DateTime(2026),
        transactionId: 't',
        accountId: 'cash',
      ),
      act: (bloc) => bloc
        ..add(const AmountChanged(50.0))
        ..add(const SubmitExpense()),
      skip: 1,
      expect: () => [
        isA<AddExpenseWizardState>().having(
          (s) => s.status,
          'status',
          FormStatus.processing,
        ),
        isA<AddExpenseWizardState>()
            .having((s) => s.status, 'status', FormStatus.error)
            .having(
              (s) => s.errorMessage,
              'errorMessage',
              'Could not save the expense. Try again.',
            ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'WizardStarted resets status and transactionId',
      build: () => bloc,
      act: (bloc) {
        bloc.add(const WizardStarted());
      },
      expect: () => [
        isA<AddExpenseWizardState>()
            .having((s) => s.status, 'status reset', FormStatus.initial)
            .having((s) => s.transactionId, 'new tx id', 'test-uuid'),
        isA<AddExpenseWizardState>().having(
          (s) => s.accountId,
          'first account',
          'cash',
        ),
      ],
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'a changed amount also changes what another payer paid',
      build: () => bloc,
      seed: () => AddExpenseWizardState(
        expenseDate: DateTime(2026),
        transactionId: 't',
        groupId: 'group-1',
        groupMembers: testMembers,
        amountTotal: 40,
        payers: const [PayerModel(userId: 'user-2', amountPaid: 40)],
      ),
      act: (bloc) => bloc.add(const AmountChanged(90)),
      verify: (bloc) {
        expect(bloc.state.payers, const [
          PayerModel(userId: 'user-2', amountPaid: 90),
        ]);
        expect(bloc.state.splits.map((s) => s.computedAmount), [45, 45]);
      },
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'a receipt that cannot be uploaded now is kept for the sync',
      build: () {
        final image = MockXFile();
        when(() => image.path).thenReturn('/small.jpg');
        when(
          () => imageCompressionService.compressImage(any()),
        ).thenAnswer((_) async => image);
        when(
          () => storageFileApi.upload(
            any(),
            any(),
            fileOptions: any(named: 'fileOptions'),
          ),
        ).thenThrow(Exception('offline'));
        return bloc;
      },
      act: (bloc) => bloc.add(const ReceiptSelected('/receipt.jpg')),
      verify: (bloc) {
        expect(bloc.state.receiptLocalPath, '/receipt.jpg');
        expect(bloc.state.receiptCloudUrl, isNull);
        expect(bloc.state.isUploadingReceipt, isFalse);
      },
    );

    blocTest<AddExpenseWizardBloc, AddExpenseWizardState>(
      'changing back to personal clears the group and its receipt',
      build: () => bloc,
      seed: () => AddExpenseWizardState(
        expenseDate: DateTime(2026),
        transactionId: 't',
        groupId: 'group-1',
        selectedGroup: testGroup,
        receiptLocalPath: '/receipt.jpg',
        receiptCloudUrl: 'group-1/t.jpg',
      ),
      act: (bloc) => bloc.add(const GroupSelected(null)),
      verify: (bloc) {
        expect(bloc.state.groupId, isNull);
        expect(bloc.state.selectedGroup, isNull);
        expect(bloc.state.receiptLocalPath, isNull);
        expect(bloc.state.receiptCloudUrl, isNull);
      },
    );

    final otherGroup = GroupEntity(
      id: 'group-2',
      name: 'Trip',
      type: GroupType.trip,
      currency: 'EUR',
      createdBy: 'user-1',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    test('people of a group chosen before do not join the next one', () async {
      final slow = Completer<Either<Failure, List<GroupMember>>>();
      when(
        () => groupsRepository.getGroupMembers('group-1'),
      ).thenAnswer((_) => slow.future);
      when(
        () => groupsRepository.getGroupMembers('group-2'),
      ).thenAnswer((_) async => Right([testMembers.first]));

      bloc.add(GroupSelected(testGroup));
      await pumpEventQueue();
      expect(bloc.state.isSplitValid, isFalse);
      bloc.add(GroupSelected(otherGroup));
      await pumpEventQueue();
      slow.complete(Right(testMembers));
      await pumpEventQueue();

      expect(bloc.state.groupId, 'group-2');
      expect(bloc.state.groupMembers, [testMembers.first]);
      expect(bloc.state.splits.map((s) => s.userId), ['user-1']);
      expect(bloc.state.isSplitValid, isTrue);
    });

    test('a group whose people cannot be loaded cannot be saved', () async {
      when(
        () => groupsRepository.getGroupMembers('group-1'),
      ).thenAnswer((_) async => Right(testMembers));
      when(
        () => groupsRepository.getGroupMembers('group-2'),
      ).thenAnswer((_) async => const Left(CacheFailure('x')));

      bloc
        ..add(const AmountChanged(10))
        ..add(GroupSelected(testGroup));
      await pumpEventQueue();
      bloc.add(GroupSelected(otherGroup));
      await pumpEventQueue();

      expect(bloc.state.status, FormStatus.error);
      expect(bloc.state.splits, isEmpty);
      bloc.add(const SubmitExpense());
      await pumpEventQueue();
      verifyNever(() => repository.createExpense(any()));
    });

    test('every way of splitting follows what is entered', () async {
      when(
        () => groupsRepository.getGroupMembers('group-1'),
      ).thenAnswer((_) async => Right(testMembers));
      Future<List<double>> after(List<AddExpenseWizardEvent> events) async {
        events.forEach(bloc.add);
        await pumpEventQueue();
        return [for (final s in bloc.state.splits) s.computedAmount];
      }

      expect(await after([const AmountChanged(90), GroupSelected(testGroup)]), [
        45,
        45,
      ]);
      expect(
        await after([
          const SplitModeChanged(SplitMode.shares),
          const SplitValueChanged('user-1', 2),
        ]),
        [60, 30],
      );
      expect(await after([const AmountChanged(30)]), [20, 10]);
      await after([
        const SplitValueChanged('user-1', 0),
        const SplitValueChanged('user-2', 0),
      ]);
      expect(bloc.state.isSplitValid, isFalse);
      expect(
        await after([
          const SplitModeChanged(SplitMode.exact),
          const SplitValueChanged('user-1', 10),
        ]),
        [10, 0],
      );
      expect(bloc.state.isSplitValid, isFalse);
      await after([const SplitValueChanged('user-2', 20)]);
      expect(bloc.state.isSplitValid, isTrue);
      await after([
        const SplitModeChanged(SplitMode.percent),
        const SplitValueChanged('user-1', 80),
      ]);
      expect(bloc.state.isSplitValid, isFalse);
      bloc.add(const SubmitExpense());
      await pumpEventQueue();
      expect(bloc.state.errorMessage, 'Invalid splits');
    });
  });
}
