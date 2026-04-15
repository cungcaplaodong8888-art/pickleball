class MatchModel {
  final String id;
  final String hostId;
  final String? courtId;
  final DateTime? matchTime;
  final String status;
  final String? reportedBy;
  final String? disputeReason;
  final String? resolvedBy;
  final DateTime createdAt;
  // Joined fields
  final String? hostName;
  final String? courtName;
  final List<String> playerIds;
  final List<Map<String, dynamic>> playerProfiles;
  final int playerCount;
  final int capacity;
  final double pricePerSlot;
  final List<int>? teamAScore;
  final List<int>? teamBScore;
  final int setsPlayed;
  final String? title;
  final String? matchType;
  final String? skillLevel;
  final String? notes;
  final String? courtImageUrl;
  final String? roomImageUrl;
  final double? courtLatitude;
  final double? courtLongitude;


  MatchModel({
    required this.id,
    required this.hostId,
    this.courtId,
    this.matchTime,
    required this.status,
    this.reportedBy,
    this.disputeReason,
    this.resolvedBy,
    required this.createdAt,
    this.hostName,
    this.courtName,
    this.playerIds = const [],
    this.playerProfiles = const [],
    this.playerCount = 0,
    this.capacity = 2,
    this.pricePerSlot = 0.0,
    this.teamAScore,
    this.teamBScore,
    this.setsPlayed = 1,
    this.title,
    this.matchType,
    this.skillLevel,
    this.notes,
    this.courtImageUrl,
    this.roomImageUrl,
    this.courtLatitude,
    this.courtLongitude,
  });


  bool get isOpen => status == 'open';
  bool get isFull => playerCount >= capacity;
  bool get isPendingConfirmation => status == 'pending_confirmation';
  bool get isDisputed => status == 'disputed';
  bool get isCompleted => status == 'completed';
  bool get isSocial => courtId != null;
  String? get resolvedImageUrl => roomImageUrl ?? courtImageUrl;


  factory MatchModel.fromJson(Map<String, dynamic> json) {
    final host = json['profiles'] as Map<String, dynamic>?;
    final court = json['courts'] as Map<String, dynamic>?;
    final players = json['match_players'] as List?;
    final matchResults = json['match_results'] as List?;
    Map<String, dynamic>? resultObj;
    if (matchResults != null && matchResults.isNotEmpty) {
      resultObj = matchResults.first as Map<String, dynamic>;
    }

    final metadata = json['metadata'] as Map<String, dynamic>? ?? {};


    return MatchModel(
      id: json['id']?.toString() ?? '',
      hostId: json['host_id']?.toString() ?? '',
      courtId: json['court_id'] as String?,
      matchTime: json['match_time'] != null
          ? DateTime.tryParse(json['match_time'] as String)
          : null,
      status: json['status'] as String? ?? 'open',
      reportedBy: json['reported_by'] as String?,
      disputeReason: json['dispute_reason'] as String?,
      resolvedBy: json['resolved_by'] as String?,
      createdAt: DateTime.tryParse(json['created_at'] ?? '') ?? DateTime.now(),
      hostName: host?['display_name'] as String? ?? 'Host',
      courtName: court?['name'] as String?,
      playerIds: players != null
          ? players
              .map((p) =>
                  (p as Map<String, dynamic>)['user_id']?.toString() ?? '')
              .toList()
          : [],
      playerProfiles:
          players != null ? players.cast<Map<String, dynamic>>() : [],
      playerCount: players?.length ?? 0,
      capacity: json['capacity'] as int? ?? 2,
      pricePerSlot: (json['price_per_slot'] as num?)?.toDouble() ?? 0.0,
      teamAScore: resultObj?['team_a_score'] != null
          ? List<int>.from(resultObj!['team_a_score'] as List)
          : [0],
      teamBScore: resultObj?['team_b_score'] != null
          ? List<int>.from(resultObj!['team_b_score'] as List)
          : null,
      setsPlayed: resultObj?['sets_played'] as int? ?? 1,
      title: metadata['title'] as String?,
      matchType: metadata['match_type'] as String?,
      skillLevel: metadata['skill_level'] as String?,
      notes: metadata['notes'] as String?,
      roomImageUrl: metadata['image_url'] as String?,
      courtImageUrl: court?['image_url'] as String?,
      courtLatitude: (court?['latitude'] as num?)?.toDouble(),
      courtLongitude: (court?['longitude'] as num?)?.toDouble(),
    );

  }

  Map<String, dynamic> toInsertJson() => {
        'host_id': hostId,
        'court_id': courtId,
        'match_time': matchTime?.toIso8601String(),
        'status': status,
        'capacity': capacity,
        'price_per_slot': pricePerSlot,
        'metadata': {
          'title': title,
          'match_type': matchType,
          'skill_level': skillLevel,
          'notes': notes,
        },
      };

}
