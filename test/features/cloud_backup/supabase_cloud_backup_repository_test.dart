import 'dart:convert';

import 'package:expense_tracker/features/cloud_backup/data/supabase_cloud_backup_repository.dart';
import 'package:expense_tracker/features/cloud_backup/domain/cloud_backup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const row = {'id': 'b1', 'created_at': '2026-05-01T10:00:00Z', 'records': 4};
  final backup = CloudBackup(
    id: 'b1',
    createdAt: DateTime.utc(2026, 5, 1, 10),
    records: 4,
  );
  late List<http.Request> requests;

  SupabaseCloudBackupRepository answering(Object body, [int status = 200]) {
    requests = [];
    return SupabaseCloudBackupRepository(
      SupabaseClient(
        'http://localhost',
        'key',
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response(
            jsonEncode(body),
            status,
            headers: {'content-type': 'application/json'},
            request: request,
          );
        }),
      ),
    );
  }

  test('lists without the contents', () async {
    expect(await answering([row]).list(), [backup]);
    expect(requests.single.url.query, isNot(contains('payload')));
  });

  test('downloads one', () async {
    expect(await answering({'payload': '{}'}).download('b1'), '{}');
  });

  test('saves on top of the newest one it knows', () async {
    final saved = await answering([
      row,
    ]).save(base: 'b0', records: 4, payload: '{}');
    expect(saved, backup);
    expect(jsonDecode(requests.single.body), {
      'p_base': 'b0',
      'p_records': 4,
      'p_payload': '{}',
    });
  });

  test('tells a conflict from any other refusal', () {
    Future<void> save(String code) => answering({
      'code': code,
      'message': 'no',
    }, 409).save(base: null, records: 1, payload: '{}');
    expect(save('PT409'), throwsA(isA<BackupConflict>()));
    expect(save('42501'), throwsA(isA<PostgrestException>()));
  });

  test('a guest has nothing to delete', () async {
    final repository = answering({});
    expect(repository.userId, isNull);
    await repository.deleteAll();
    expect(requests, isEmpty);
  });
}
