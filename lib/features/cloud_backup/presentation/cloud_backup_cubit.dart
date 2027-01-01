import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:expense_tracker/core/constants/app_constants.dart';
import 'package:expense_tracker/core/events/data_change_event.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:expense_tracker/features/settings/domain/repositories/data_management_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum CloudBackupStatus {
  idle,
  working,

  /// Could not reach the server. Tried again after the next change.
  failed,

  /// The server has data this device never saw. The user has to choose.
  choose,
}

class CloudBackupState extends Equatable {
  const CloudBackupState({
    this.isSignedIn = false,
    this.isOn = false,
    this.status = CloudBackupStatus.idle,
    this.backups = const [],
  });

  final bool isSignedIn;
  final bool isOn;
  final CloudBackupStatus status;

  /// Newest first.
  final List<CloudBackup> backups;

  CloudBackup? get latest => backups.firstOrNull;
  bool get isBusy => status == CloudBackupStatus.working;

  @override
  List<Object?> get props => [isSignedIn, isOn, status, backups];
}

/// Keeps a copy of the user's own data on the server, once they turn it on.
class CloudBackupCubit extends Cubit<CloudBackupState> {
  CloudBackupCubit({
    required CloudBackupRepository repository,
    required DataManagementRepository data,
    required SharedPreferences prefs,
    required Stream<DataChangedEvent> changes,
    Stream<void>? authChanges,
    Duration delay = const Duration(seconds: 20),
    void Function()? onRestored,
  }) : _repository = repository,
       _data = data,
       _prefs = prefs,
       _delay = delay,
       _onRestored = onRestored,
       super(const CloudBackupState()) {
    _subscriptions = [
      changes.listen((_) => _schedule()),
      ?authChanges?.listen(
        (_) => unawaited(load()),
        onError: (Object e) => log.warning('[CloudBackup] Auth stream: $e'),
      ),
    ];
  }

  final CloudBackupRepository _repository;
  final DataManagementRepository _data;
  final SharedPreferences _prefs;
  final Duration _delay;
  final void Function()? _onRestored;
  late final List<StreamSubscription<void>> _subscriptions;
  Timer? _timer;
  Future<bool>? _running;
  String? _loadedFor;

  // What this device knows, per user: whether backup is on, the newest backup
  // it has seen and a fingerprint of the data in it.
  Map<String, dynamic> _known(String userId) {
    try {
      final json = _prefs.getString('cloud_backup_v1_$userId');
      if (json != null) return jsonDecode(json) as Map<String, dynamic>;
    } catch (e) {
      log.warning('[CloudBackup] Ignoring an unreadable entry: $e');
    }
    return const {};
  }

  Future<void> _remember(String userId, Map<String, dynamic> changes) =>
      _prefs.setString(
        'cloud_backup_v1_$userId',
        jsonEncode({..._known(userId), ...changes}),
      );

  void _emit(CloudBackupStatus status, {List<CloudBackup>? backups}) {
    if (isClosed) return;
    final user = _repository.userId;
    emit(
      CloudBackupState(
        isSignedIn: user != null,
        isOn: user != null && _known(user)['on'] == true,
        status: status,
        backups: user == null ? const [] : backups ?? state.backups,
      ),
    );
  }

  /// Reads the state for whoever is signed in now.
  Future<void> load() async {
    final user = _repository.userId;
    if (user == _loadedFor) return;
    _loadedFor = user;
    _timer?.cancel();
    _emit(CloudBackupStatus.idle, backups: const []);
    if (user == null) return;
    try {
      final backups = await _repository.list();
      if (_repository.userId != user) return;
      final isOn = _known(user)['on'] == true;
      final isNew =
          backups.isNotEmpty && backups.first.id != _known(user)['base'];
      // Logging out empties the device. Forgetting what it knew makes sure the
      // next entry does not end up as a new, almost empty copy.
      final isEmpty = backups.isNotEmpty && await _localRecords() == 0;
      if (isEmpty) await _remember(user, {'base': null, 'hash': null});
      final mustChoose = isEmpty || (isOn && isNew);
      _emit(
        mustChoose ? CloudBackupStatus.choose : CloudBackupStatus.idle,
        backups: backups,
      );
      if (isOn && !mustChoose) _schedule();
    } catch (e) {
      log.warning('[CloudBackup] Could not read the backups: $e');
      _loadedFor = null; // so that the next sign-in event tries again
      _emit(CloudBackupStatus.failed);
    }
  }

  Future<int?> _localRecords() async =>
      (await _data.getAllDataForBackup()).fold((_) => null, _count);

  /// Tries again what failed while the app was in the background or offline.
  Future<void> resume() async {
    if (state.status != CloudBackupStatus.failed) return;
    if (_loadedFor == null) return load();
    await backUp(automatic: true);
  }

  /// Keeps this device's data and makes it the newest copy.
  Future<void> keepThisDevice() async {
    final user = _repository.userId;
    if (user == null) return;
    await _remember(user, {'on': true});
    await backUp(replace: true);
  }

  Future<void> turnOn() async {
    final user = _repository.userId;
    if (user == null) return;
    await _remember(user, {'on': true});
    await backUp();
  }

  Future<void> turnOff({required bool deleteCopies}) async {
    final user = _repository.userId;
    if (user == null) return;
    _timer?.cancel();
    if (deleteCopies) {
      try {
        await _repository.deleteAll();
        await _remember(user, {'base': null, 'hash': null});
      } catch (e) {
        log.warning('[CloudBackup] Could not delete the copies: $e');
        _emit(CloudBackupStatus.failed);
        return;
      }
    }
    await _remember(user, {'on': false});
    _emit(CloudBackupStatus.idle, backups: deleteCopies ? const [] : null);
  }

  void _schedule() {
    if (!state.isOn || state.status == CloudBackupStatus.choose) return;
    _timer?.cancel();
    _timer = Timer(_delay, () => unawaited(backUp(automatic: true)));
  }

  /// Saves what is waiting, for when the app goes to the background.
  Future<void> flush() async {
    if (_timer?.isActive ?? false) {
      _timer!.cancel();
      await backUp(automatic: true);
    }
  }

  /// Whether the server has everything afterwards. [replace] puts this device's
  /// data on top even if another device saved something since.
  Future<bool> backUp({bool automatic = false, bool replace = false}) async {
    while (_running != null) {
      await _running;
    }
    final run = _backUp(automatic: automatic, replace: replace);
    _running = run;
    try {
      return await run;
    } finally {
      _running = null;
    }
  }

  Future<bool> _backUp({required bool automatic, required bool replace}) async {
    final user = _repository.userId;
    if (user == null || _known(user)['on'] != true) return false;
    final all = (await _data.getAllDataForBackup()).fold((_) => null, (d) => d);
    if (all == null) {
      _emit(CloudBackupStatus.failed);
      return false;
    }
    final records = _count(all);
    // An emptied or new device must not add an empty copy by itself.
    if (automatic && records == 0) return false;

    final data = jsonEncode(all.toJson());
    final hash = sha256.convert(utf8.encode(data)).toString();
    final known = _known(user);
    if (!replace && known['hash'] == hash) {
      _emit(CloudBackupStatus.idle);
      return true;
    }

    _emit(CloudBackupStatus.working);
    try {
      final saved = await _repository.save(
        base: replace
            ? (await _repository.list()).firstOrNull?.id
            : known['base'] as String?,
        records: records,
        payload:
            '{"${AppConstants.backupFormatVersionKey}":"${AppConstants.backupFormatVersion}",'
            '"${AppConstants.backupDataKey}":$data}',
      );
      await _remember(user, {'base': saved.id, 'hash': hash});
      _emit(CloudBackupStatus.idle, backups: await _listOr([saved]));
      return true;
    } on BackupConflict {
      _emit(CloudBackupStatus.choose, backups: await _listOr(state.backups));
      return false;
    } catch (e) {
      log.warning('[CloudBackup] Could not save: $e');
      _emit(CloudBackupStatus.failed);
      return false;
    }
  }

  Future<List<CloudBackup>> _listOr(List<CloudBackup> fallback) async {
    try {
      return await _repository.list();
    } catch (_) {
      return fallback;
    }
  }

  /// Replaces the data on this device with [backup]. Returns whether it worked;
  /// if not, the device still has what it had.
  Future<bool> restore(CloudBackup backup) async {
    final user = _repository.userId;
    if (user == null) return false;
    _timer?.cancel();
    _emit(CloudBackupStatus.working);
    try {
      final json =
          jsonDecode(await _repository.download(backup.id))
              as Map<String, dynamic>;
      if (json[AppConstants.backupFormatVersionKey] !=
          AppConstants.backupFormatVersion) {
        throw const FormatException('Made by another version of the app');
      }
      final data = AllData.fromJson(
        json[AppConstants.backupDataKey] as Map<String, dynamic>,
      );
      final restored = await _data.restoreData(data);
      if (restored.isLeft()) throw StateError('$restored');
      final backups = await _listOr(state.backups);
      // No fingerprint: an older copy that was restored becomes the newest.
      await _remember(user, {'base': backups.firstOrNull?.id, 'hash': null});
      _emit(CloudBackupStatus.idle, backups: backups);
      _onRestored?.call();
      return true;
    } catch (e, s) {
      log.warning('[CloudBackup] Could not restore: $e\n$s');
      _emit(CloudBackupStatus.failed);
      return false;
    }
  }

  static int _count(AllData data) =>
      data.accounts.length +
      data.expenses.length +
      data.incomes.length +
      (data.budgets?.length ?? 0) +
      (data.goals?.length ?? 0) +
      (data.recurringRules?.length ?? 0);

  @override
  Future<void> close() {
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    return super.close();
  }
}
