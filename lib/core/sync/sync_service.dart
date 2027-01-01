import 'dart:io';
import 'dart:async';
import 'package:expense_tracker/core/sync/models/sync_mutation_model.dart';
import 'package:expense_tracker/core/sync/outbox_repository.dart';
import 'package:expense_tracker/features/groups/data/models/group_model.dart';
import 'package:expense_tracker/features/groups/data/models/group_member_model.dart';
import 'package:hive_ce/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:expense_tracker/core/utils/logger.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:expense_tracker/core/network/connectivity_ext.dart';
import 'package:http/http.dart' as http;

enum SyncServiceStatus { synced, syncing, offline, error }

class SyncService {
  final SupabaseClient _client;
  final OutboxRepository _outboxRepository;
  final Connectivity _connectivity;
  final Box<GroupModel> _groupBox;
  final Box<GroupMemberModel> _groupMemberBox;

  final _statusController = StreamController<SyncServiceStatus>.broadcast();
  Stream<SyncServiceStatus> get statusStream => _statusController.stream;

  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  RealtimeChannel? _groupsChannel;
  RealtimeChannel? _groupMembersChannel;

  bool _isSyncing = false;
  bool _rerunRequested = false;
  static const int _maxRetries = 5;
  static const String _rpcPrefix = 'rpc/';

  SyncService(
    this._client,
    this._outboxRepository,
    this._connectivity,
    this._groupBox,
    this._groupMemberBox,
  ) {
    _safeAddStatus(SyncServiceStatus.synced);
    _connectivitySubscription = _connectivity.onConnectivityChanged.listen((
      result,
    ) {
      if (!result.isOnline) {
        _safeAddStatus(SyncServiceStatus.offline);
      } else {
        // Online: Do not emit 'synced' here to avoid flicker.
        // processOutbox will emit 'syncing' then 'synced'/'error'.
        unawaited(
          processOutbox().catchError((e, s) {
            log.severe("Failed to process outbox in background: $e\n$s");
          }),
        );
      }
    });
  }

  Future<void> initializeRealtime() async {
    try {
      if (_groupsChannel == null) {
        _groupsChannel = _client.channel('public:groups');
        _groupsChannel!
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'groups',
              callback: (payload) {
                log.info('Realtime update for groups: ${payload.eventType}');
                _handleGroupChange(payload);
              },
            )
            .subscribe();
      }

      if (_groupMembersChannel == null) {
        _groupMembersChannel = _client.channel('public:group_members');
        _groupMembersChannel!
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'group_members',
              callback: (payload) {
                log.info(
                  'Realtime update for group_members: ${payload.eventType}',
                );
                _handleGroupMemberChange(payload);
              },
            )
            .subscribe();
      }
    } catch (e, s) {
      log.severe('Failed to initialize realtime: $e\n$s');
    }
  }

  void dispose() {
    _connectivitySubscription?.cancel();
    _statusController.close();
    stopRealtime();
  }

  /// Stops listening for server changes on logout. Unlike [dispose] the service
  /// stays usable, because it is a singleton that the next login reuses.
  void stopRealtime() {
    if (_groupsChannel != null) {
      _client.removeChannel(_groupsChannel!);
      _groupsChannel = null;
    }
    if (_groupMembersChannel != null) {
      _client.removeChannel(_groupMembersChannel!);
      _groupMembersChannel = null;
    }
  }

  void _handleGroupChange(PostgresChangePayload payload) {
    try {
      if (payload.eventType == PostgresChangeEvent.delete) {
        final id = payload.oldRecord['id'];
        if (id == null || id is! String || id.isEmpty) {
          log.warning('Received delete event with invalid ID: $id');
          return;
        }
        _groupBox.delete(id);
        return;
      }

      final newRecord = payload.newRecord;
      if (newRecord.isEmpty) return;

      final serverGroup = GroupModel.fromJson(newRecord);
      final localGroup = _groupBox.get(serverGroup.id);

      if (localGroup == null) {
        _groupBox.put(serverGroup.id, serverGroup);
      } else {
        if (serverGroup.updatedAt.isAfter(localGroup.updatedAt)) {
          _groupBox.put(serverGroup.id, serverGroup);
        }
      }
    } catch (e, s) {
      log.severe('Error handling group realtime payload: $e\n$s');
    }
  }

  void _handleGroupMemberChange(PostgresChangePayload payload) {
    try {
      if (payload.eventType == PostgresChangeEvent.delete) {
        final id = payload.oldRecord['id'];
        if (id == null || id is! String || id.isEmpty) {
          log.warning('Received delete event with invalid ID: $id');
          return;
        }
        _groupMemberBox.delete(id);
        return;
      }

      final newRecord = payload.newRecord;
      if (newRecord.isEmpty) return;

      final serverMember = GroupMemberModel.fromJson(newRecord);
      final localMember = _groupMemberBox.get(serverMember.id);

      if (localMember == null) {
        _groupMemberBox.put(serverMember.id, serverMember);
        unawaited(
          _ensureGroupExists(serverMember.groupId).catchError((e, s) {
            log.severe("Failed to ensure group exists in background: $e\n$s");
          }),
        );
      } else {
        // Last-Write-Wins check for member
        if (serverMember.updatedAt.isAfter(localMember.updatedAt)) {
          _groupMemberBox.put(serverMember.id, serverMember);
        } else {
          log.info('Ignoring stale update for group member ${serverMember.id}');
        }
      }
    } catch (e, s) {
      log.severe('Error handling group member realtime payload: $e\n$s');
    }
  }

  Future<void> _ensureGroupExists(String groupId) async {
    if (!_groupBox.containsKey(groupId)) {
      try {
        log.info('Fetching missing group $groupId for new member...');
        final groupData = await _client
            .from('groups')
            .select()
            .eq('id', groupId)
            .single();
        final group = GroupModel.fromJson(groupData);
        await _groupBox.put(group.id, group);
      } catch (e, s) {
        log.warning('Failed to fetch missing group $groupId: $e\n$s');
      }
    }
  }

  /// Sends every queued change, oldest first.
  ///
  /// A call made while a run is in progress makes that run go round once more,
  /// so a change queued mid-run is not left waiting for the next trigger.
  Future<void> processOutbox() async {
    if (_statusController.isClosed) return;
    if (_isSyncing) {
      _rerunRequested = true;
      return;
    }
    _isSyncing = true;
    _safeAddStatus(SyncServiceStatus.syncing);

    try {
      SyncServiceStatus result;
      do {
        _rerunRequested = false;
        result = await _drainOutbox();
      } while (_rerunRequested && result == SyncServiceStatus.synced);
      _safeAddStatus(result);
    } catch (e, s) {
      log.severe('Outbox process error: $e\n$s');
      _safeAddStatus(SyncServiceStatus.error);
    } finally {
      _isSyncing = false;
    }
  }

  Future<SyncServiceStatus> _drainOutbox() async {
    final pendingItems = _outboxRepository.getPendingItems();
    if (pendingItems.isEmpty) return SyncServiceStatus.synced;

    log.info('Syncing ${pendingItems.length} items...');
    var result = SyncServiceStatus.synced;
    // Later changes to a record must not overtake an earlier one that failed.
    final blockedRecords = <String>{};

    for (final item in pendingItems) {
      final recordKey = '${item.table}/${_recordId(item)}';
      if (item.retryCount >= _maxRetries) {
        // Given up on, but kept so the change is not silently lost.
        result = SyncServiceStatus.error;
        continue;
      }
      if (blockedRecords.contains(recordKey)) continue;

      try {
        await _processItem(item);
        await _outboxRepository.markAsSent(item);
      } catch (e, s) {
        if (_isNetworkError(e)) {
          // Being offline says nothing about the change itself, so it does not
          // use up one of its attempts.
          log.info('Sync paused, network unavailable: $e');
          return SyncServiceStatus.offline;
        }
        log.warning('Failed to sync item ${item.id}: $e\n$s');
        await _outboxRepository.markAsFailed(item, e.toString());
        blockedRecords.add(recordKey);
        result = SyncServiceStatus.error;
      }
    }
    return result;
  }

  static bool _isNetworkError(Object error) =>
      error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException ||
      error is AuthRetryableFetchException;

  /// Some mutations carry their own random id and name the record they change
  /// in the payload.
  static String _recordId(SyncMutationModel item) =>
      item.payload['id'] as String? ?? item.id;

  void _safeAddStatus(SyncServiceStatus status) {
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  Future<void> _processItem(SyncMutationModel item) async {
    final table = item.table;
    final payload = Map<String, dynamic>.from(item.payload);

    final receiptPath = payload.remove('x_local_receipt_path');
    if (receiptPath is String) {
      await _uploadReceipt(item, payload, receiptPath);
    }

    if (table.startsWith(_rpcPrefix)) {
      await _client.rpc(table.substring(_rpcPrefix.length), params: payload);
      return;
    }

    final hasRelations =
        table == 'expenses' &&
        (payload.containsKey('payers') || payload.containsKey('splits'));

    switch (item.operation) {
      case OpType.create:
        if (hasRelations) {
          await _createExpenseWithRelations(payload, item.id);
        } else {
          await _client.from(table).upsert(payload);
        }
      case OpType.update:
        if (hasRelations) {
          await _updateExpenseWithRelations(payload, _recordId(item));
        } else {
          final updated = await _client
              .from(table)
              .update(payload)
              .eq('id', _recordId(item))
              .select();
          if (updated.isEmpty) {
            // Deleted on the server, or no longer ours to edit. Inserting the
            // partial payload instead would create a broken duplicate.
            throw StateError('No $table row ${_recordId(item)} to update');
          }
        }
      case OpType.delete:
        if (table == 'group_members' &&
            payload.containsKey('group_id') &&
            payload.containsKey('user_id')) {
          await _client
              .from(table)
              .delete()
              .eq('group_id', payload['group_id'])
              .eq('user_id', payload['user_id']);
        } else {
          await _client.from(table).delete().eq('id', _recordId(item));
        }
    }
  }

  /// Uploads a receipt picked while offline and records its storage path.
  ///
  /// The expense matters more than its picture: on the last attempt it is sent
  /// without the receipt rather than dropped.
  Future<void> _uploadReceipt(
    SyncMutationModel item,
    Map<String, dynamic> payload,
    String localPath,
  ) async {
    final file = File(localPath);
    if (!file.existsSync()) {
      log.warning('Receipt file is gone; sending the expense without it.');
      return;
    }
    final name = payload['p_client_generated_id'] ?? item.id;
    final folder = payload['p_group_id'] ?? 'personal';
    final uploadPath = '$folder/$name.${localPath.split('.').last}';
    try {
      await _client.storage
          .from('receipts')
          .upload(
            uploadPath,
            file,
            fileOptions: const FileOptions(upsert: true),
          );
      payload['p_receipt_url'] = uploadPath;
    } catch (e, s) {
      if (_isNetworkError(e) || item.retryCount < _maxRetries - 1) rethrow;
      log.warning('Receipt upload failed, sending without it: $e\n$s');
    }
  }

  /// Replaces an expense with its payers and splits in one transaction.
  Future<void> _updateExpenseWithRelations(
    Map<String, dynamic> payload,
    String expenseId,
  ) async {
    await _client.rpc(
      'update_expense_with_relations',
      params: {
        'p_expense_id': expenseId,
        'p_expense_data': Map<String, dynamic>.from(payload)
          ..remove('payers')
          ..remove('splits'),
        'p_payers': _payerRows(payload),
        'p_splits': _splitRows(payload),
      },
    );
  }

  static List<Map<String, dynamic>> _payerRows(Map<String, dynamic> payload) =>
      [
        for (final payer in _relations(payload, 'payers'))
          {'payer_user_id': payer['userId'], 'amount': payer['amount']},
      ];

  static List<Map<String, dynamic>> _splitRows(Map<String, dynamic> payload) =>
      [
        for (final split in _relations(payload, 'splits'))
          {
            'user_id': split['userId'],
            'amount': split['amount'],
            'split_type': split['splitTypeValue'],
          },
      ];

  /// Hive returns nested maps as `Map<dynamic, dynamic>` after a restart, so
  /// filtering on `Map<String, dynamic>` would drop every row.
  static Iterable<Map<dynamic, dynamic>> _relations(
    Map<String, dynamic> payload,
    String key,
  ) => (payload[key] as List<dynamic>? ?? const []).whereType<Map>();

  Future<void> _createExpenseWithRelations(
    Map<String, dynamic> payload,
    String expenseId,
  ) async {
    final expensePayload = Map<String, dynamic>.from(payload)
      ..remove('payers')
      ..remove('splits');
    expensePayload['id'] ??= expenseId;

    await _client.from('expenses').upsert(expensePayload);

    final id = expensePayload['id'];
    final payers = [
      for (final row in _payerRows(payload)) {'expense_id': id, ...row},
    ];
    if (payers.isNotEmpty) {
      await _client.from('expense_payers').delete().eq('expense_id', id);
      await _client.from('expense_payers').insert(payers);
    }

    final splits = [
      for (final row in _splitRows(payload)) {'expense_id': id, ...row},
    ];
    if (splits.isNotEmpty) {
      await _client.from('expense_splits').delete().eq('expense_id', id);
      await _client.from('expense_splits').insert(splits);
    }
  }
}
