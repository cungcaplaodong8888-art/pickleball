// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'court_service_model.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

CourtService _$CourtServiceFromJson(Map<String, dynamic> json) => CourtService(
      id: json['id'] as String,
      courtId: json['courtId'] as String,
      name: json['name'] as String,
      price: (json['price'] as num).toDouble(),
      unit: json['unit'] as String,
      description: json['description'] as String?,
      isActive: json['isActive'] as bool,
      createdAt: json['createdAt'] == null
          ? null
          : DateTime.parse(json['createdAt'] as String),
    );

Map<String, dynamic> _$CourtServiceToJson(CourtService instance) =>
    <String, dynamic>{
      'id': instance.id,
      'courtId': instance.courtId,
      'name': instance.name,
      'price': instance.price,
      'unit': instance.unit,
      'description': instance.description,
      'isActive': instance.isActive,
      'createdAt': instance.createdAt?.toIso8601String(),
    };
