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
  final String? courtOwnerId;
  final List<String> playerIds;
  final List<Map<String, dynamic>> playerProfiles;
  final int playerCount;
  final int waitlistCount;
  final int capacity;
  final double pricePerSlot;
  final List<int>? teamAScore;
  final List<int>? teamBScore;
  final int setsPlayed;
  final String? title;
  final String? matchType;
  final String? skillLevel;
  final String? genderRule;
  final String? mode;
  final String? notes;
  final String? courtImageUrl;
  final String? roomImageUrl;
  final double? courtLatitude;
  final double? courtLongitude;
  final int durationMinutes;
  final int minRequiredPlayers;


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
    this.courtOwnerId,
    this.playerIds = const [],
    this.playerProfiles = const [],
    this.playerCount = 0,
    this.waitlistCount = 0,
    this.capacity = 2,
    this.pricePerSlot = 0.0,
    this.teamAScore,
    this.teamBScore,
    this.setsPlayed = 1,
    this.title,
    this.matchType,
    this.skillLevel,
    this.genderRule,
    this.mode,
    this.notes,
    this.courtImageUrl,
    this.roomImageUrl,
    this.courtLatitude,
    this.courtLongitude,
    this.durationMinutes = 120,
    this.minRequiredPlayers = 2,
  });


  bool get isOpen => status == 'open';
  bool get isFull => playerCount >= capacity;
  bool get isPendingConfirmation => status == 'pending_confirmation';
  bool get isDisputed => status == 'disputed';
  bool get isCompleted => status == 'completed';
  bool get isSocial => courtId != null;
  String? get resolvedImageUrl => roomImageUrl ?? courtImageUrl;
  DateTime? get endTime =>
      matchTime?.add(Duration(minutes: durationMinutes));
  String get effectiveMode {
    if (mode != null && mode!.trim().isNotEmpty) return mode!.trim();
    if (capacity <= 2) return '1v1';
    if (capacity <= 4) return '2v2';
    if (capacity <= 6) return '3v3';
    return '4v4';
  }


  factory MatchModel.fromJson(Map<String, dynamic> json) {
    final host = json['profiles'] as Map<String, dynamic>?;
    final court = json['courts'] as Map<String, dynamic>?;
    final playersRaw = json['match_players'];
    final players = playersRaw is List ? playersRaw : null;
    final matchResults = json['match_results'] as List?;
    Map<String, dynamic>? resultObj;
    if (matchResults != null && matchResults.isNotEmpty) {
      final first = matchResults.first;
      if (first is Map) {
        resultObj = Map<String, dynamic>.from(first);
      }
    }

    final metadataRaw = json['metadata'];
    final metadata = metadataRaw is Map<String, dynamic> ? metadataRaw : <String, dynamic>{};

    int mainCount = 0;
    int waitCount = 0;
    if (players != null) {
      for (final p in players) {
        if (p is Map) {
          if (p['status']?.toString() == 'waitlist') {
            waitCount++;
          } else {
            mainCount++;
          }
        }
      }
    }

    return MatchModel(
      id: json['id']?.toString() ?? '',
      hostId: json['host_id']?.toString() ?? '',
      courtId: json['court_id']?.toString(),
      matchTime: json['match_time'] != null
          ? DateTime.tryParse(json['match_time'].toString())
          : null,
      status: json['status']?.toString() ?? 'open',
      reportedBy: json['reported_by']?.toString(),
      disputeReason: json['dispute_reason']?.toString(),
      resolvedBy: json['resolved_by']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now(),
      hostName: host?['display_name']?.toString() ?? 'Host',
      courtName: court?['name']?.toString(),
      courtOwnerId: court?['owner_id']?.toString(),
      playerIds: players != null
          ? players
              .map((p) => p is Map ? p['user_id']?.toString() ?? '' : '')
              .where((id) => id.isNotEmpty)
              .toList()
          : const [],
      playerProfiles: players != null 
          ? players.map((p) => Map<String, dynamic>.from(p as Map)).toList() 
          : const [],
      playerCount: mainCount,
      waitlistCount: waitCount,
      capacity: (json['capacity'] as num?)?.toInt() ?? 2,
      pricePerSlot: (json['price_per_slot'] as num?)?.toDouble() ?? 0.0,
      teamAScore: resultObj?['team_a_score'] is List
          ? List<int>.from(resultObj!['team_a_score'] as List)
          : const [0],
      teamBScore: resultObj?['team_b_score'] is List
          ? List<int>.from(resultObj!['team_b_score'] as List)
          : null,
      setsPlayed: (resultObj?['sets_played'] as num?)?.toInt() ?? 1,
      title: metadata['title']?.toString(),
      matchType: metadata['match_type']?.toString(),
      skillLevel: metadata['skill_level']?.toString(),
      genderRule: metadata['gender_rule']?.toString(),
      mode: metadata['mode']?.toString(),
      notes: metadata['notes']?.toString(),
      roomImageUrl: metadata['image_url']?.toString(),
      courtImageUrl: court?['image_url']?.toString(),
      courtLatitude: (court?['latitude'] as num?)?.toDouble(),
      courtLongitude: (court?['longitude'] as num?)?.toDouble(),
      durationMinutes: (metadata['duration_minutes'] as num?)?.toInt() ?? 120,
      minRequiredPlayers:
          (metadata['min_required_players'] as num?)?.toInt() ?? 2,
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
          'gender_rule': genderRule,
          'mode': mode,
          'notes': notes,
          'duration_minutes': durationMinutes,
          'min_required_players': minRequiredPlayers,
        },
      };

}
