import 'package:equatable/equatable.dart';

/// One complete copy of the user's own data on the server.
class CloudBackup extends Equatable {
  const CloudBackup({
    required this.id,
    required this.createdAt,
    required this.records,
  });

  factory CloudBackup.fromJson(Map<String, dynamic> json) => CloudBackup(
    id: json['id'] as String,
    createdAt: DateTime.parse(json['created_at'] as String),
    records: json['records'] as int,
  );

  final String id;
  final DateTime createdAt;

  /// How many transactions, accounts, budgets, goals and rules are in it.
  final int records;

  @override
  List<Object?> get props => [id, createdAt, records];
}

/// Another device saved a backup this one does not know of.
class BackupConflict implements Exception {
  const BackupConflict();
}

abstract class CloudBackupRepository {
  /// Null while nobody is signed in.
  String? get userId;

  /// Newest first.
  Future<List<CloudBackup>> list();
  Future<String> download(String id);

  /// [base] is the newest backup this device knows of. Throws [BackupConflict]
  /// if the server has a newer one.
  Future<CloudBackup> save({
    required String? base,
    required int records,
    required String payload,
  });
  Future<void> deleteAll();
}
