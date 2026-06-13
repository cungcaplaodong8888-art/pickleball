class MatchInvitation {
  final String id;
  final String matchId;
  final String hostId;
  final String invitee_id;
  final String status;
  final DateTime createdAt;
  final String? hostName;
  final String? hostAvatarUrl;
  final String? matchTitle;

  MatchInvitation({
    required this.id,
    required this.matchId,
    required this.hostId,
    required this.invitee_id,
    required this.status,
    required this.createdAt,
    this.hostName,
    this.hostAvatarUrl,
    this.matchTitle,
  });

  factory MatchInvitation.fromJson(Map<String, dynamic> json) {
    final hostProfile = json['host_profile'] as Map<String, dynamic>?;
    final match = json['matches'] as Map<String, dynamic>?;
    final metadata = match?['metadata'] as Map<String, dynamic>? ?? const {};

    return MatchInvitation(
      id: json['id'] as String,
      matchId: json['match_id'] as String,
      hostId: json['host_id'] as String,
      invitee_id: json['invitee_id'] as String,
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      hostName: hostProfile?['display_name'] as String?,
      hostAvatarUrl: hostProfile?['avatar_url'] as String?,
      matchTitle: metadata['title'] as String? ?? match?['title'] as String?,
    );
  }
}
