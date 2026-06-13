import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/match_invitation_model.dart';
import '../core/services/app_sound_service.dart';

class MatchInvitationProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;
  List<MatchInvitation> _invitations = [];
  bool _isLoading = false;
  RealtimeChannel? _channel;

  List<MatchInvitation> get invitations => _invitations;
  List<MatchInvitation> get pendingCount => _invitations.where((i) => i.status == 'pending').toList();
  bool get isLoading => _isLoading;

  Future<void> loadInvitations(String userId) async {
    _isLoading = true;
    notifyListeners();
    try {
      final res = await _supabase
          .from('match_invitations')
          .select('*, matches(title), host_profile:profiles!host_id(display_name, avatar_url)')
          .eq('invitee_id', userId)
          .order('created_at', ascending: false);

      _invitations = (res as List).map((j) => MatchInvitation.fromJson(j)).toList();
      _subscribeToRealtime(userId);
    } catch (e) {
      debugPrint('[MatchInvitationProvider] load error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _subscribeToRealtime(String userId) {
    _channel?.unsubscribe();
    _channel = _supabase
        .channel('public:match_invitations:invitee_id=eq.$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'match_invitations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'invitee_id',
            value: userId,
          ),
          callback: (payload) async {
            // Fetch the full record with joins when a new one is inserted
            final newId = payload.newRecord['id'];
            final res = await _supabase
                .from('match_invitations')
                .select('*, matches(title), host_profile:profiles!host_id(display_name, avatar_url)')
                .eq('id', newId)
                .single();
            
            _invitations.insert(0, MatchInvitation.fromJson(res));
            AppSoundService.play(AppSound.notificationPop);
            notifyListeners();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'match_invitations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'invitee_id',
            value: userId,
          ),
          callback: (payload) {
            final updatedId = payload.newRecord['id'];
            final idx = _invitations.indexWhere((i) => i.id == updatedId);
            if (idx != -1) {
              // Simplistic update for status changes
              final old = _invitations[idx];
              _invitations[idx] = MatchInvitation(
                id: old.id,
                matchId: old.matchId,
                hostId: old.hostId,
                invitee_id: old.invitee_id,
                status: payload.newRecord['status'] as String,
                createdAt: old.createdAt,
                hostName: old.hostName,
                hostAvatarUrl: old.hostAvatarUrl,
                matchTitle: old.matchTitle,
              );
              notifyListeners();
            }
          },
        )
        .subscribe();
  }

  Future<bool> respondToInvitation(String invitationId, String status) async {
    try {
      await _supabase
          .from('match_invitations')
          .update({'status': status})
          .eq('id', invitationId);
          
      // If accepted, add to match participants (logic usually on backend, but we update locally)
      final idx = _invitations.indexWhere((i) => i.id == invitationId);
      if (idx != -1) {
        final old = _invitations[idx];
        _invitations[idx] = MatchInvitation(
          id: old.id,
          matchId: old.matchId,
          hostId: old.hostId,
          invitee_id: old.invitee_id,
          status: status,
          createdAt: old.createdAt,
          hostName: old.hostName,
          hostAvatarUrl: old.hostAvatarUrl,
          matchTitle: old.matchTitle,
        );
        notifyListeners();
      }
      return true;
    } catch (e) {
      debugPrint('[MatchInvitationProvider] respond error: $e');
      return false;
    }
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
