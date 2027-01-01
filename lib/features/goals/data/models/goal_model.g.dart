// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'goal_model.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class GoalModelAdapter extends TypeAdapter<GoalModel> {
  @override
  final typeId = 6;

  @override
  GoalModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return GoalModel(
      id: fields[0] as String,
      name: fields[1] as String,
      targetAmount: (fields[2] as num).toDouble(),
      targetDate: fields[3] as DateTime?,
      iconName: fields[4] as String?,
      description: fields[5] as String?,
      statusIndex: (fields[6] as num).toInt(),
      totalSavedCache: (fields[7] as num).toDouble(),
      createdAt: fields[8] as DateTime,
      achievedAt: fields[9] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, GoalModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.targetAmount)
      ..writeByte(3)
      ..write(obj.targetDate)
      ..writeByte(4)
      ..write(obj.iconName)
      ..writeByte(5)
      ..write(obj.description)
      ..writeByte(6)
      ..write(obj.statusIndex)
      ..writeByte(7)
      ..write(obj.totalSavedCache)
      ..writeByte(8)
      ..write(obj.createdAt)
      ..writeByte(9)
      ..write(obj.achievedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is GoalModelAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

GoalModel _$GoalModelFromJson(Map<String, dynamic> json) => GoalModel(
  id: json['id'] as String,
  name: json['name'] as String,
  targetAmount: (json['targetAmount'] as num).toDouble(),
  targetDate: json['targetDate'] == null
      ? null
      : DateTime.parse(json['targetDate'] as String),
  iconName: json['iconName'] as String?,
  description: json['description'] as String?,
  statusIndex: (json['statusIndex'] as num).toInt(),
  totalSavedCache: (json['totalSavedCache'] as num).toDouble(),
  createdAt: DateTime.parse(json['createdAt'] as String),
  achievedAt: json['achievedAt'] == null
      ? null
      : DateTime.parse(json['achievedAt'] as String),
);

Map<String, dynamic> _$GoalModelToJson(GoalModel instance) => <String, dynamic>{
  'id': instance.id,
  'name': instance.name,
  'targetAmount': instance.targetAmount,
  'targetDate': instance.targetDate?.toIso8601String(),
  'iconName': instance.iconName,
  'description': instance.description,
  'statusIndex': instance.statusIndex,
  'totalSavedCache': instance.totalSavedCache,
  'createdAt': instance.createdAt.toIso8601String(),
  'achievedAt': instance.achievedAt?.toIso8601String(),
};
