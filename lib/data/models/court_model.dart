import 'dart:convert';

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
  final String? openTime;
  final String? closeTime;
  final String? courtType;
  final List<String> amenities;
  final double rating;
  final int reviewCount;
  final bool isActive;
  final List<CourtUnit> units;
  // ── Cluster support ──────────────────────────────────────────
  /// FK to court_clusters.id — null means standalone venue.
  final String? clusterId;
  /// Denormalized cluster name for display (joined from court_clusters).
  final String? clusterName;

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
    this.openTime,
    this.closeTime,
    this.courtType,
    this.amenities = const [],
    this.rating = 0.0,
    this.reviewCount = 0,
    this.isActive = true,
    required this.createdAt,
    this.units = const [],
    this.clusterId,
    this.clusterName,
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
        openTime: json['open_time'] as String?,
        closeTime: json['close_time'] as String?,
        courtType: json['court_type'] as String?,
        amenities: _toStringList(json['amenities']),
        rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
        reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
        isActive: json['is_active'] as bool? ?? true,
        latitude: _toDouble(json['latitude']),
        longitude: _toDouble(json['longitude']),
        createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
        units: (json['units_data'] as List?)
                ?.map((j) => CourtUnit.fromJson(j))
                .toList() ??
            [],
        clusterId: json['cluster_id'] as String?,
        // cluster_name comes from a join: court_clusters(name)
        clusterName: (json['court_clusters'] as Map?)?['name'] as String?,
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
        'open_time': openTime,
        'close_time': closeTime,
        'court_type': courtType,
        'amenities': amenities,
        'image_url': imageUrl,
        'rating': rating,
        'review_count': reviewCount,
        'is_active': isActive,
        'units_data': units.map((u) => u.toJson()).toList(),
        'cluster_id': clusterId,
      };

  static double _toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    if (value is String) {
      final normalized = value.trim().replaceAll(',', '.');
      return double.tryParse(normalized) ?? 0.0;
    }
    return 0.0;
  }

  static List<String> _toStringList(dynamic value) {
    if (value == null) return const [];
    if (value is List) {
      return value
          .map((item) => item?.toString().trim() ?? '')
          .where((item) => item.isNotEmpty)
          .toList();
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return const [];
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List) {
          return decoded
              .map((item) => item?.toString().trim() ?? '')
              .where((item) => item.isNotEmpty)
              .toList();
        }
      } catch (_) {
        return trimmed
            .replaceAll('{', '')
            .replaceAll('}', '')
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList();
      }
    }
    return const [];
  }
}

class CourtUnit {
  final String id;
  final String name;
  final String openTime;
  final String closeTime;
  final int pricePerHour;
  final List<PeakPrice> peakPrices;

  CourtUnit({
    required this.id,
    required this.name,
    required this.openTime,
    required this.closeTime,
    required this.pricePerHour,
    this.peakPrices = const [],
  });

  factory CourtUnit.fromJson(Map<String, dynamic> json) => CourtUnit(
        id: json['id']?.toString() ?? '',
        name: json['name'] as String? ?? '',
        openTime: json['open_time'] as String? ?? '06:00',
        closeTime: json['close_time'] as String? ?? '22:00',
        pricePerHour: (json['price_per_hour'] as num?)?.toInt() ?? 0,
        peakPrices: (json['peak_prices'] as List?)
                ?.map((j) => PeakPrice.fromJson(j))
                .toList() ??
            [],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'open_time': openTime,
        'close_time': closeTime,
        'price_per_hour': pricePerHour,
        'peak_prices': peakPrices.map((p) => p.toJson()).toList(),
      };
}

class PeakPrice {
  final String start;
  final String end;
  final int price;

  PeakPrice({required this.start, required this.end, required this.price});

  factory PeakPrice.fromJson(Map<String, dynamic> json) => PeakPrice(
        start: json['start'] as String? ?? '17:00',
        end: json['end'] as String? ?? '22:00',
        price: (json['price'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'start': start,
        'end': end,
        'price': price,
      };
}
