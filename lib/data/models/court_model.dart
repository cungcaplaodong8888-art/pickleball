// Schema: courts(id, name, latitude, longitude, address, city, created_at)
class Court {
  final String id;
  final String name;
  final String address;
  final String? city;
  final double latitude;
  final double longitude;
  final DateTime createdAt;
  final String? imageUrl;
  final String? ownerId;
  final int? subCourtCount;
  final int? pricePerHour;

  Court({
    required this.id,
    required this.name,
    required this.address,
    this.city,
    required this.latitude,
    required this.longitude,
    this.imageUrl,
    this.ownerId,
    this.subCourtCount,
    this.pricePerHour,
    required this.createdAt,
  });

  factory Court.fromJson(Map<String, dynamic> json) => Court(
        id: json['id']?.toString() ?? '',
        name: json['name'] as String? ?? '',
        address: json['address'] as String? ?? '',
        city: json['city'] as String?,
        imageUrl: json['image_url'] as String?,
        ownerId: json['owner_id'] as String?,
        subCourtCount: json['sub_court_count'] as int?,
        pricePerHour: json['price_per_hour'] as int?,
        latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
        longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'city': city,
        'latitude': latitude,
    'longitude': longitude,
    'owner_id': ownerId,
    'sub_court_count': subCourtCount,
    'price_per_hour': pricePerHour,
    'image_url': imageUrl,
  };
}
