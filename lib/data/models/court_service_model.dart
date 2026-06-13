import 'package:json_annotation/json_annotation.dart';

part 'court_service_model.g.dart';

@JsonSerializable(fieldRename: FieldRename.snake)
class CourtService {
  final String id;
  final String courtId;
  final String name;
  final double price;
  final String unit;
  final String? description;
  final bool isActive;
  final DateTime? createdAt;

  CourtService({
    required this.id,
    required this.courtId,
    required this.name,
    required this.price,
    required this.unit,
    this.description,
    required this.isActive,
    this.createdAt,
  });

  factory CourtService.fromJson(Map<String, dynamic> json) =>
      _$CourtServiceFromJson(json);

  Map<String, dynamic> toJson() => _$CourtServiceToJson(this);

  CourtService copyWith({
    String? id,
    String? courtId,
    String? name,
    double? price,
    String? unit,
    String? description,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return CourtService(
      id: id ?? this.id,
      courtId: courtId ?? this.courtId,
      name: name ?? this.name,
      price: price ?? this.price,
      unit: unit ?? this.unit,
      description: description ?? this.description,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
