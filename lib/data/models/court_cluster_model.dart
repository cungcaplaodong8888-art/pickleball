/// Model for a court cluster (Cụm sân).
///
/// A cluster groups multiple Court venues (cơ sở) under one brand/name.
/// Example: "Pickleball Đống Đa" cluster → Cơ sở 1 (Tây Sơn), Cơ sở 2 (Láng Hạ)
class CourtCluster {
  final String id;
  final String name;
  final String ownerId;
  final String? description;
  final DateTime createdAt;

  const CourtCluster({
    required this.id,
    required this.name,
    required this.ownerId,
    this.description,
    required this.createdAt,
  });

  factory CourtCluster.fromJson(Map<String, dynamic> json) => CourtCluster(
        id: json['id']?.toString() ?? '',
        name: json['name'] as String? ?? '',
        ownerId: json['owner_id']?.toString() ?? '',
        description: json['description'] as String?,
        createdAt:
            DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'owner_id': ownerId,
        'description': description,
        'created_at': createdAt.toIso8601String(),
      };

  CourtCluster copyWith({
    String? id,
    String? name,
    String? ownerId,
    String? description,
    DateTime? createdAt,
  }) =>
      CourtCluster(
        id: id ?? this.id,
        name: name ?? this.name,
        ownerId: ownerId ?? this.ownerId,
        description: description ?? this.description,
        createdAt: createdAt ?? this.createdAt,
      );

  @override
  String toString() => 'CourtCluster(id: $id, name: $name)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CourtCluster && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
