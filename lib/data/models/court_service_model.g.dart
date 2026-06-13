// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'court_service_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CourtService _$CourtServiceFromJson(Map<String, dynamic> json) => CourtService(
      id: json['id'] as String,
      courtId: json['court_id'] as String,
      name: json['name'] as String,
      price: (json['price'] as num).toDouble(),
      unit: json['unit'] as String,
      description: json['description'] as String?,
      isActive: json['is_active'] as bool,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$CourtServiceToJson(CourtService instance) =>
    <String, dynamic>{
      'id': instance.id,
      'court_id': instance.courtId,
      'name': instance.name,
      'price': instance.price,
      'unit': instance.unit,
      'description': instance.description,
      'is_active': instance.isActive,
      'created_at': instance.createdAt?.toIso8601String(),
    };
