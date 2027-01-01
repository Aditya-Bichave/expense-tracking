import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseCloudBackupRepository implements CloudBackupRepository {
  SupabaseCloudBackupRepository(this._client);

  final SupabaseClient _client;

  static const _table = 'user_backups';
  static const _conflict = 'PT409';

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<List<CloudBackup>> list() async {
    final rows = await _client
        .from(_table)
        .select('id, created_at, records')
        .order('created_at', ascending: false);
    return [for (final row in rows) CloudBackup.fromJson(row)];
  }

  @override
  Future<String> download(String id) async {
    final row = await _client
        .from(_table)
        .select('payload')
        .eq('id', id)
        .single();
    return row['payload'] as String;
  }

  @override
  Future<CloudBackup> save({
    required String? base,
    required int records,
    required String payload,
  }) async {
    try {
      final rows = await _client.rpc<List<dynamic>>(
        'save_backup',
        params: {'p_base': base, 'p_records': records, 'p_payload': payload},
      );
      return CloudBackup.fromJson(rows.single as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.code == _conflict || e.message == 'backup_conflict') {
        throw const BackupConflict();
      }
      rethrow;
    }
  }

  @override
  Future<void> deleteAll() async {
    final id = userId;
    if (id != null) await _client.from(_table).delete().eq('user_id', id);
  }
}
