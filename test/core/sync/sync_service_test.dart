import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/core/sync/outbox_repository.dart';
import 'package:expense_tracker/core/sync/sync_service.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockOutboxRepository extends Mock implements OutboxRepository {}

class MockConnectivity extends Mock implements Connectivity {}

class MockBox<T> extends Mock implements Box<T> {}

class MockSupabaseStorageClient extends Mock implements SupabaseStorageClient {}

class MockStorageFileApi extends Mock implements StorageFileApi {}

class MockSupabaseQueryBuilder extends Mock implements SupabaseQueryBuilder {}

void main() {
  late MockSupabaseClient mockSupabaseClient;
  late MockOutboxRepository mockOutboxRepository;
  late MockConnectivity mockConnectivity;
  late MockBox<GroupModel> mockGroupBox;
  late MockBox<GroupMemberModel> mockGroupMemberBox;
  late MockSupabaseStorageClient mockStorageClient;
  late MockStorageFileApi mockStorageFileApi;
  late MockSupabaseQueryBuilder mockQueryBuilder;

  setUpAll(() {
    registerFallbackValue(File(''));
    registerFallbackValue(const FileOptions());
    registerFallbackValue(
      SyncMutationModel(
        id: 'fallback',
        table: 'fallback',
        operation: OpType.create,
        payload: {},
        createdAt: DateTime.now(),
      ),
    );
  });

  setUp(() {
    mockSupabaseClient = MockSupabaseClient();
    mockOutboxRepository = MockOutboxRepository();
    mockConnectivity = MockConnectivity();
    mockGroupBox = MockBox<GroupModel>();
    mockGroupMemberBox = MockBox<GroupMemberModel>();
    mockStorageClient = MockSupabaseStorageClient();
    mockStorageFileApi = MockStorageFileApi();
    mockQueryBuilder = MockSupabaseQueryBuilder();

    when(() => mockSupabaseClient.storage).thenReturn(mockStorageClient);
    when(() => mockStorageClient.from(any())).thenReturn(mockStorageFileApi);
    when(
      () => mockSupabaseClient.from(any()),
    ).thenAnswer((_) => mockQueryBuilder);
  });

  late Directory dir;
  late File receipt;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sync-receipt-test');
    receipt = File('${dir.path}/photo.jpg')..writeAsBytesSync([1, 2, 3]);
    when(
      () => mockConnectivity.onConnectivityChanged,
    ).thenAnswer((_) => const Stream.empty());
    when(() => mockOutboxRepository.markAsSent(any())).thenAnswer((_) async {});
    when(
      () => mockOutboxRepository.markAsFailed(any(), any()),
    ).thenAnswer((_) async {});
    when(
      () =>
          mockSupabaseClient.rpc<dynamic>(any(), params: any(named: 'params')),
    ).thenAnswer((_) => _FakeRpc());
  });

  tearDown(() => dir.deleteSync(recursive: true));

  SyncMutationModel expense({required String path, int retryCount = 0}) =>
      SyncMutationModel(
        id: 'tx1',
        table: 'rpc/create_expense_transaction',
        operation: OpType.create,
        payload: {
          'p_group_id': 'g1',
          'p_client_generated_id': 'c1',
          'x_local_receipt_path': path,
        },
        createdAt: DateTime(2026),
        retryCount: retryCount,
      );

  Future<void> sync(SyncMutationModel item) async {
    when(() => mockOutboxRepository.getPendingItems()).thenReturn([item]);
    final service = SyncService(
      mockSupabaseClient,
      mockOutboxRepository,
      mockConnectivity,
      mockGroupBox,
      mockGroupMemberBox,
    );
    await service.processOutbox();
    service.dispose();
  }

  Map<String, dynamic> sentParams() =>
      verify(
            () => mockSupabaseClient.rpc<dynamic>(
              'create_expense_transaction',
              params: captureAny(named: 'params'),
            ),
          ).captured.single
          as Map<String, dynamic>;

  void stubUpload(Future<String> Function() answer) => when(
    () => mockStorageFileApi.upload(
      any(),
      any(),
      fileOptions: any(named: 'fileOptions'),
    ),
  ).thenAnswer((_) => answer());

  test(
    'a wizard expense is sent through its RPC with the receipt path',
    () async {
      stubUpload(() async => '');

      final item = expense(path: receipt.path);
      await sync(item);

      verify(
        () => mockStorageFileApi.upload(
          'g1/c1.jpg',
          any(),
          fileOptions: any(named: 'fileOptions'),
        ),
      ).called(1);
      final params = sentParams();
      // A path, not a public URL: the bucket is private.
      expect(params['p_receipt_url'], 'g1/c1.jpg');
      expect(params.containsKey('x_local_receipt_path'), isFalse);
      verify(() => mockOutboxRepository.markAsSent(item)).called(1);
      verifyNever(() => mockSupabaseClient.from(any()));
    },
  );

  test(
    'a receipt that no longer exists does not hold up the expense',
    () async {
      await sync(expense(path: '${dir.path}/gone.jpg'));

      expect(sentParams().containsKey('p_receipt_url'), isFalse);
      verifyNever(
        () => mockStorageFileApi.upload(
          any(),
          any(),
          fileOptions: any(named: 'fileOptions'),
        ),
      );
    },
  );

  test(
    'a failed upload is retried, then given up without losing the expense',
    () async {
      stubUpload(() async => throw const StorageException('denied'));

      final first = expense(path: receipt.path);
      await sync(first);
      verify(() => mockOutboxRepository.markAsFailed(first, any())).called(1);
      verifyNever(
        () => mockSupabaseClient.rpc<dynamic>(
          any(),
          params: any(named: 'params'),
        ),
      );

      final last = expense(path: receipt.path, retryCount: 4);
      await sync(last);
      expect(sentParams().containsKey('p_receipt_url'), isFalse);
      verify(() => mockOutboxRepository.markAsSent(last)).called(1);
    },
  );
}

class _FakeRpc extends Fake implements PostgrestFilterBuilder<dynamic> {
  @override
  Future<U> then<U>(
    FutureOr<U> Function(dynamic value) onValue, {
    Function? onError,
  }) async => onValue(null);
}
