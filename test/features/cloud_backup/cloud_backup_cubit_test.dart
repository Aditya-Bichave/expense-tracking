import 'dart:async';
import 'dart:convert';

import 'package:dartz/dartz.dart';
import 'package:expense_tracker/core/error/failure.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/features/accounts/data/models/asset_account_model.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:expense_tracker/features/cloud_backup/presentation/cloud_backup_cubit.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Behaves like the server: refuses a copy from a device that is behind.
class _Server implements CloudBackupRepository {
  @override
  String? userId = 'u1';
  final copies = <(CloudBackup, String)>[];
  bool offline = false;

  void _reach() {
    if (offline) throw Exception('offline');
  }

  @override
  Future<List<CloudBackup>> list() async {
    _reach();
    return [for (final (backup, _) in copies) backup];
  }

  @override
  Future<String> download(String id) async {
    _reach();
    return copies.firstWhere((copy) => copy.$1.id == id).$2;
  }

  @override
  Future<CloudBackup> save({
    required String? base,
    required int records,
    required String payload,
  }) async {
    _reach();
    if (copies.firstOrNull?.$1.id != base) throw const BackupConflict();
    final backup = CloudBackup(
      id: 'b${copies.length}',
      createdAt: DateTime(2026, 1, 1, copies.length),
      records: records,
    );
    copies.insert(0, (backup, payload));
    return backup;
  }

  @override
  Future<void> deleteAll() async {
    _reach();
    copies.clear();
  }
}

class _Device implements DataManagementRepository {
  List<String> accounts = ['Cash'];
  bool broken = false;

  @override
  Future<Either<Failure, AllData>> getAllDataForBackup() async => broken
      ? const Left(CacheFailure('broken'))
      : Right(
          AllData(
            accounts: [
              for (final name in accounts)
                AssetAccountModel(
                  id: name,
                  name: name,
                  typeIndex: 0,
                  initialBalance: 1,
                ),
            ],
            expenses: [],
            incomes: [],
            categories: [],
          ),
        );

  @override
  Future<Either<Failure, void>> restoreData(AllData data) async {
    if (broken) return const Left(CacheFailure('broken'));
    accounts = [for (final account in data.accounts) account.name];
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> clearAllData() async => const Right(null);
}

void main() {
  late _Server server;
  late _Device device;
  late StreamController<DataChangedEvent> changes;
  late StreamController<void> auth;
  var restored = 0;
  const change = DataChangedEvent(
    type: DataChangeType.expense,
    reason: DataChangeReason.added,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    server = _Server();
    device = _Device();
    changes = StreamController.broadcast();
    auth = StreamController.broadcast();
    restored = 0;
  });

  Future<CloudBackupCubit> start() async {
    final cubit = CloudBackupCubit(
      repository: server,
      data: device,
      prefs: await SharedPreferences.getInstance(),
      changes: changes.stream,
      authChanges: auth.stream,
      delay: const Duration(milliseconds: 10),
      onRestored: () => restored++,
    );
    addTearDown(cubit.close);
    await cubit.load();
    return cubit;
  }

  Future<void> afterDelay() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  test('nothing leaves the device until it is turned on', () async {
    final cubit = await start();
    changes.add(change);
    await afterDelay();
    expect(server.copies, isEmpty);
    expect(await cubit.backUp(), isFalse);

    await cubit.turnOn();
    expect(server.copies, hasLength(1));
    expect(cubit.state.isOn, isTrue);
    expect(cubit.state.latest?.records, 1);
  });

  test('a change is saved after a pause, and only if there is one', () async {
    final cubit = await start();
    await cubit.turnOn();
    changes.add(change); // a new theme, for example: the data is the same
    await afterDelay();
    expect(server.copies, hasLength(1));

    device.accounts.add('Bank');
    changes
      ..add(change)
      ..add(change);
    await afterDelay();
    expect(server.copies, hasLength(2));
    expect(cubit.state.status, CloudBackupStatus.idle);
  });

  test('going to the background saves what is waiting', () async {
    final cubit = await start();
    await cubit.turnOn();
    device.accounts.add('Bank');
    changes.add(change);
    await Future<void>.delayed(Duration.zero);
    await cubit.flush();
    expect(server.copies, hasLength(2));
  });

  test('offline, it is tried again on return', () async {
    final cubit = await start();
    await cubit.turnOn();
    device.accounts.add('Bank');
    server.offline = true;
    expect(await cubit.backUp(), isFalse);
    expect(cubit.state.status, CloudBackupStatus.failed);

    server.offline = false;
    await cubit.resume();
    expect(server.copies, hasLength(2));
    expect(cubit.state.status, CloudBackupStatus.idle);
  });

  test('a start without internet recovers on return', () async {
    server.offline = true;
    final cubit = await start();
    expect(cubit.state.status, CloudBackupStatus.failed);
    server.offline = false;
    await cubit.resume();
    expect(cubit.state.status, CloudBackupStatus.idle);
  });

  test('a second device has to choose', () async {
    final first = await start();
    await first.turnOn();
    await first.close();
    SharedPreferences.setMockInitialValues({});
    device.accounts = ['Other phone'];
    final second = await start();
    expect(second.state.status, CloudBackupStatus.idle);

    await second.turnOn();
    expect(second.state.status, CloudBackupStatus.choose);
    expect(server.copies, hasLength(1));
    changes.add(change);
    await afterDelay();
    expect(server.copies, hasLength(1), reason: 'not behind their back');

    await second.keepThisDevice();
    expect(server.copies.first.$2, contains('Other phone'));
    expect(second.state.status, CloudBackupStatus.idle);
  });

  test('after logging out and in, the data is offered back', () async {
    final cubit = await start();
    await cubit.turnOn();
    server.userId = null;
    auth.add(null);
    device.accounts = [];
    await afterDelay();
    expect(cubit.state, const CloudBackupState());

    server.userId = 'u1';
    auth.add(null);
    await afterDelay();
    expect(cubit.state.status, CloudBackupStatus.choose);

    // An entry made before choosing must not replace the good copy.
    device.accounts = ['New'];
    expect(await cubit.backUp(), isFalse);
    expect(server.copies, hasLength(1));

    expect(await cubit.restore(cubit.state.latest!), isTrue);
    expect(device.accounts, ['Cash']);
    expect(restored, 1);
    expect(cubit.state.status, CloudBackupStatus.idle);
  });

  test('an emptied device does not save an empty copy by itself', () async {
    final cubit = await start();
    await cubit.turnOn();
    device.accounts = [];
    changes.add(change);
    await afterDelay();
    expect(server.copies, hasLength(1));
  });

  test('restoring fails safely', () async {
    final cubit = await start();
    await cubit.turnOn();
    final good = cubit.state.latest!;
    device.broken = true;
    expect(await cubit.restore(good), isFalse);
    expect(await cubit.backUp(), isFalse);

    device.broken = false;
    final other = jsonDecode(server.copies.single.$2) as Map<String, dynamic>;
    server.copies[0] = (good, jsonEncode({...other, 'formatVersion': '9'}));
    expect(await cubit.restore(good), isFalse);
    expect(device.accounts, ['Cash']);
    expect(restored, 0);
  });

  test('turning off can keep or delete the copies', () async {
    final cubit = await start();
    await cubit.turnOn();
    await cubit.turnOff(deleteCopies: false);
    expect(server.copies, hasLength(1));
    expect(cubit.state.isOn, isFalse);

    await cubit.turnOn();
    server.offline = true;
    await cubit.turnOff(deleteCopies: true);
    expect(cubit.state.isOn, isTrue, reason: 'the copies are still there');

    server.offline = false;
    await cubit.turnOff(deleteCopies: true);
    expect(server.copies, isEmpty);
    await cubit.turnOn();
    expect(server.copies, hasLength(1));
  });
}
