enum UserRole { player, owner, admin, staff }

class AppUser {
  final String id;
  final String email;
  final String displayName;
  final String? photoUrl;
  final int eloRating;
  final int xpTotal;
  final int wins;
  final int matchesPlayed;
  final bool isAdmin;
  final UserRole role;
  final DateTime? createdAt;
  final int loyaltyPoints;
  final bool isVerified;
  final bool isApplyingOwner;
  final String? phoneNumber;
  final String? managedById;
  final bool isActive;

  AppUser({
    required this.id,
    required this.email,
    required this.displayName,
    this.photoUrl,
    this.eloRating = 1000,
    this.xpTotal = 0,
    this.wins = 0,
    this.matchesPlayed = 0,
    this.isAdmin = false,
    this.role = UserRole.player,
    this.createdAt,
    this.loyaltyPoints = 0,
    this.isVerified = false,
    this.isApplyingOwner = false,
    this.phoneNumber,
    this.managedById,
    this.isActive = true,
  });

  int get losses => matchesPlayed - wins < 0 ? 0 : matchesPlayed - wins;
  double get winRate => matchesPlayed == 0 ? 0 : wins / matchesPlayed;

  String get rankTitle {
    if (eloRating >= 2000) return 'Diamond';
    if (eloRating >= 1700) return 'Platinum';
    if (eloRating >= 1400) return 'Gold';
    if (eloRating >= 1200) return 'Silver';
    return 'Bronze';
  }

  // Schema: profiles(id, display_name, avatar_url, elo_rating, xp_total, wins, matches_played, created_at)
  // role is stored in auth.users metadata, not profiles
  factory AppUser.fromJson(Map<String, dynamic> json) {
    // Helper để parse int an toàn từ num/int/double/String
    int _parseInt(dynamic v, int fallback) {
      if (v == null) return fallback;
      if (v is int) return v;
      if (v is double) return v.toInt();
      if (v is num) return v.toInt();
      if (v is String) return int.tryParse(v) ?? fallback;
      return fallback;
    }

    return AppUser(
      id:           json['id']?.toString() ?? '',
      email:        json['email'] as String? ?? '',
      displayName:  json['display_name'] as String? ?? 'User',
      photoUrl:     json['avatar_url'] as String?,
      eloRating:    _parseInt(json['elo_rating'], 1000),
      xpTotal:      _parseInt(json['xp_total'] ?? json['elo_rating'], 0),
      wins:         _parseInt(json['wins'], 0),
      matchesPlayed: _parseInt(json['matches_played'], 0),
      isAdmin:      json['is_admin'] as bool? ?? false,
      role: UserRole.values.firstWhere(
        (e) => e.name == ((json['role'] as String?) ?? 'player').trim().toLowerCase(),
        orElse: () => UserRole.player,
      ),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
      loyaltyPoints: _parseInt(json['loyalty_points'], 0),
      isVerified:      json['is_verified']      as bool? ?? false,
      isApplyingOwner: json['is_applying_owner'] as bool? ?? false,
      phoneNumber:     json['phone']             as String?,
      managedById:     json['managed_by_id']     as String?,
      isActive:        json['is_active']         as bool? ?? true,
    );
  }

  Map<String, dynamic> toUpdateJson() => {
        'display_name': displayName,
        'avatar_url': photoUrl,
      };

  Map<String, dynamic> toJson() => {
        'id':             id,
        'display_name':   displayName,
        'avatar_url':     photoUrl,
        'elo_rating':     eloRating,
        'xp_total':       xpTotal,
        'wins':           wins,
        'matches_played': matchesPlayed,
        'is_admin':       isAdmin,
        'role':           role.name,
        'loyalty_points': loyaltyPoints,
        'is_verified':       isVerified,
        'is_applying_owner': isApplyingOwner,
        'phone':             phoneNumber,
        'managed_by_id':     managedById,
        'is_active':         isActive,
      };

  AppUser copyWith({
    String? displayName,
    String? photoUrl,
    int? eloRating,
    int? wins,
    int? matchesPlayed,
    int? loyaltyPoints,
    bool? isVerified,
    bool? isApplyingOwner,
    String? phoneNumber,
    String? managedById,
    bool? isActive,
  }) =>
      AppUser(
        id: id,
        email: email,
        displayName: displayName ?? this.displayName,
        photoUrl: photoUrl ?? this.photoUrl,
        eloRating: eloRating ?? this.eloRating,
        wins: wins ?? this.wins,
        matchesPlayed: matchesPlayed ?? this.matchesPlayed,
        isAdmin: isAdmin,
        role: role,
        createdAt: createdAt,
        loyaltyPoints: loyaltyPoints ?? this.loyaltyPoints,
        isVerified: isVerified ?? this.isVerified,
        isApplyingOwner: isApplyingOwner ?? this.isApplyingOwner,
        phoneNumber: phoneNumber ?? this.phoneNumber,
        managedById: managedById ?? this.managedById,
        isActive: isActive ?? this.isActive,
      );
}
