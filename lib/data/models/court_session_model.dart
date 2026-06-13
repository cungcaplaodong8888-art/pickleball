class CourtSessionModel {
  final String id;
  final List<String?> teamA; // fixed 4 slots (nullable entries mean empty slot)
  final List<String?> teamB; // fixed 4 slots (nullable entries mean empty slot)
  final String? umpireId;
  final List<String> waitingList;
  final int scoreA;
  final int scoreB;
  final int winningScore;
  final String matchStatus; // e.g. playing, finished

  const CourtSessionModel({
    required this.id,
    required this.teamA,
    required this.teamB,
    required this.umpireId,
    required this.waitingList,
    required this.scoreA,
    required this.scoreB,
    required this.winningScore,
    required this.matchStatus,
  });

  factory CourtSessionModel.empty(String id) => CourtSessionModel(
        id: id,
        teamA: List<String?>.filled(4, null),
        teamB: List<String?>.filled(4, null),
        umpireId: null,
        waitingList: const [],
        scoreA: 0,
        scoreB: 0,
        winningScore: 11,
        matchStatus: 'playing',
      );

  factory CourtSessionModel.fromJson(Map<String, dynamic> json) {
    return CourtSessionModel(
      id: json['id']?.toString() ?? '',
      teamA: _parseFixedTeam(json['team_a']),
      teamB: _parseFixedTeam(json['team_b']),
      umpireId: json['umpire_id']?.toString(),
      waitingList: _parseWaiting(json['waiting_list']),
      scoreA: (json['score_a'] as num?)?.toInt() ?? 0,
      scoreB: (json['score_b'] as num?)?.toInt() ?? 0,
      winningScore: (json['winning_score'] as num?)?.toInt() ?? 11,
      matchStatus:
          (json['match_status'] as String?)?.trim().toLowerCase() ?? 'playing',
    );
  }

  CourtSessionModel copyWith({
    List<String?>? teamA,
    List<String?>? teamB,
    String? Function()? umpireId,
    List<String>? waitingList,
    int? scoreA,
    int? scoreB,
    int? winningScore,
    String? matchStatus,
  }) {
    return CourtSessionModel(
      id: id,
      teamA: teamA ?? this.teamA,
      teamB: teamB ?? this.teamB,
      umpireId: umpireId != null ? umpireId() : this.umpireId,
      waitingList: waitingList ?? this.waitingList,
      scoreA: scoreA ?? this.scoreA,
      scoreB: scoreB ?? this.scoreB,
      winningScore: winningScore ?? this.winningScore,
      matchStatus: matchStatus ?? this.matchStatus,
    );
  }

  Map<String, dynamic> toUpsertJson() => {
        'id': id,
        'team_a': teamA,
        'team_b': teamB,
        'umpire_id': umpireId,
        'waiting_list': waitingList,
        'score_a': scoreA,
        'score_b': scoreB,
        'winning_score': winningScore,
        'match_status': matchStatus,
      };

  static List<String?> _parseFixedTeam(dynamic value) {
    final raw =
        (value as List?)?.map((e) => e?.toString()).toList() ?? const [];
    final slots = List<String?>.filled(4, null);
    for (var i = 0; i < raw.length && i < 4; i++) {
      slots[i] = raw[i];
    }
    return slots;
  }

  static List<String> _parseWaiting(dynamic value) {
    return (value as List?)
            ?.map((e) => e?.toString() ?? '')
            .where((e) => e.isNotEmpty)
            .toList() ??
        const [];
  }
}
