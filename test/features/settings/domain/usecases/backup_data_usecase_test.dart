import 'dart:convert';
import 'dart:io';
import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/services/downloader_service.dart';
import 'package:expense_tracker/core/services/file_picker_service.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/expenses/data/models/expense_model.dart';
import 'package:expense_tracker/features/income/data/models/income_model.dart';
import 'package:expense_tracker/features/categories/data/models/category_model.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:expense_tracker/features/settings/domain/usecases/backup_data_usecase.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockDataManagementRepository extends Mock
    implements DataManagementRepository {}

class MockDownloaderService extends Mock implements DownloaderService {}

class MockFilePickerService extends Mock implements FilePickerService {}

void main() {
  late BackupDataUseCase useCase;
  late MockDataManagementRepository mockDataManagementRepository;
  late MockDownloaderService mockDownloaderService;
  late MockFilePickerService mockFilePickerService;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    registerFallbackValue(Uint8List(0));

    // Mock PackageInfo channel
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/package_info'),
          (MethodCall methodCall) async {
            if (methodCall.method == 'getAll') {
              return <String, dynamic>{
                'appName': 'Expense Tracker',
                'packageName': 'com.example.expense_tracker',
                'version': '1.0.0',
                'buildNumber': '1',
              };
            }
            return null;
          },
        );
  });

  setUp(() {
    mockDataManagementRepository = MockDataManagementRepository();
    mockDownloaderService = MockDownloaderService();
    mockFilePickerService = MockFilePickerService();
    useCase = BackupDataUseCase(
      dataManagementRepository: mockDataManagementRepository,
      downloaderService: mockDownloaderService,
      filePickerService: mockFilePickerService,
    );
  });

  test('returns BackupFailure when data retrieval fails', () async {
    when(
      () => mockDataManagementRepository.getAllDataForBackup(),
    ).thenAnswer((_) async => const Left(BackupFailure('Data error')));

    final result = await useCase(const BackupParams('password'));

    expect(result.isLeft(), isTrue);
    result.fold(
      (failure) => expect(failure, isA<BackupFailure>()),
      (_) => fail('Should be Left'),
    );
  });

  test('calls saveFile via service and handles success', () async {
    final allData = AllData(
      accounts: <AssetAccountModel>[],
      expenses: <ExpenseModel>[],
      incomes: <IncomeModel>[],
      categories: <CategoryModel>[],
    );
    when(
      () => mockDataManagementRepository.getAllDataForBackup(),
    ).thenAnswer((_) async => Right(allData));

    when(
      () => mockFilePickerService.saveFile(
        dialogTitle: any(named: 'dialogTitle'),
        fileName: any(named: 'fileName'),
        bytes: any(named: 'bytes'),
        mimeType: any(named: 'mimeType'),
      ),
    ).thenAnswer((_) async => '/chosen/backup.json');

    final result = await useCase(const BackupParams('password'));

    expect(result.isRight(), isTrue);
    result.fold(
      (_) => fail('Should be Right'),
      (path) => expect(path, endsWith('.json')),
    );

    // The picker writes the file, so it must be handed the encrypted content.
    final bytes =
        verify(
              () => mockFilePickerService.saveFile(
                dialogTitle: any(named: 'dialogTitle'),
                fileName: any(named: 'fileName'),
                bytes: captureAny(named: 'bytes'),
                mimeType: any(named: 'mimeType'),
              ),
            ).captured.single
            as Uint8List;
    final content = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    expect(content.keys, containsAll(['cipher', 'iv', 'salt']));
  });

  test('handles user cancellation in file picker', () async {
    final allData = AllData(
      accounts: <AssetAccountModel>[],
      expenses: <ExpenseModel>[],
      incomes: <IncomeModel>[],
      categories: <CategoryModel>[],
    );
    when(
      () => mockDataManagementRepository.getAllDataForBackup(),
    ).thenAnswer((_) async => Right(allData));

    // Mock saveFile to return null (cancel)
    when(
      () => mockFilePickerService.saveFile(
        dialogTitle: any(named: 'dialogTitle'),
        fileName: any(named: 'fileName'),
        bytes: any(named: 'bytes'),
        mimeType: any(named: 'mimeType'),
      ),
    ).thenAnswer((_) async => null);

    final result = await useCase(const BackupParams('password'));

    expect(result.isLeft(), isTrue);
    result.fold((failure) {
      expect(failure, isA<BackupFailure>());
      expect(failure.message, contains('Backup cancelled'));
    }, (_) => fail('Should be Left'));
  });

  test(
    'handles UnimplementedError from downloaderService in BackupDataUseCase',
    () async {
      final allData = AllData(
        accounts: <AssetAccountModel>[],
        expenses: <ExpenseModel>[],
        incomes: <IncomeModel>[],
        categories: <CategoryModel>[],
      );
      when(
        () => mockDataManagementRepository.getAllDataForBackup(),
      ).thenAnswer((_) async => Right(allData));

      when(
        () => mockDownloaderService.downloadFile(
          bytes: any(named: 'bytes'),
          downloadName: any(named: 'downloadName'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => throw UnimplementedError('Not supported'));

      // Note: kIsWeb is false in Flutter tests, so it calls filePickerService.
      // If we test filePickerService throwing UnimplementedError:
      when(
        () => mockFilePickerService.saveFile(
          dialogTitle: any(named: 'dialogTitle'),
          fileName: any(named: 'fileName'),
          bytes: any(named: 'bytes'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => throw UnimplementedError('Not supported'));

      final result = await useCase(const BackupParams('password'));

      expect(result.isLeft(), isTrue);
    },
  );

  for (final (what, error, type) in [
    ('the system dialog', PlatformException(code: 'io'), BackupFailure),
    ('a full disk', const FileSystemException('full'), FileSystemFailure),
    ('anything else', StateError('x'), BackupFailure),
  ]) {
    test('a backup stopped by $what is reported', () async {
      when(() => mockDataManagementRepository.getAllDataForBackup()).thenAnswer(
        (_) async => Right(
          AllData(
            accounts: const [],
            expenses: const [],
            incomes: const [],
            categories: const [],
          ),
        ),
      );
      when(
        () => mockFilePickerService.saveFile(
          dialogTitle: any(named: 'dialogTitle'),
          fileName: any(named: 'fileName'),
          bytes: any(named: 'bytes'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenThrow(error);

      final result = await useCase(const BackupParams('password'));
      expect(result.fold((f) => f.runtimeType, (_) => null), type);
    });
  }

  test('a backup whose data cannot be read is reported', () async {
    when(
      () => mockDataManagementRepository.getAllDataForBackup(),
    ).thenThrow(StateError('x'));
    final result = await useCase(const BackupParams('password'));
    expect(result.fold((f) => f.runtimeType, (_) => null), BackupFailure);
  });
}
