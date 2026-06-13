import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/modern_theme.dart';
import '../../logic/friend_provider.dart';
import 'booking_detail_screen.dart';

enum _CourtHubFilter { all, friends, near }

class PlayerCourtHubScreen extends StatefulWidget {
  const PlayerCourtHubScreen({super.key});

  @override
  State<PlayerCourtHubScreen> createState() => _PlayerCourtHubScreenState();
}

class _PlayerCourtHubScreenState extends State<PlayerCourtHubScreen> {
  _CourtHubFilter _filter = _CourtHubFilter.all;

  bool _hasAnyFriendInSession(Map<String, dynamic> r, Set<String> friendIds) {
    if (friendIds.isEmpty) return false;

    final umpire = r['umpire_id']?.toString();
    if (umpire != null && friendIds.contains(umpire)) return true;

    final a =
        (r['team_a'] as List?)?.map((e) => e?.toString()).whereType<String>() ??
            const Iterable<String>.empty();
    for (final id in a) {
      if (friendIds.contains(id)) return true;
    }

    final b =
        (r['team_b'] as List?)?.map((e) => e?.toString()).whereType<String>() ??
            const Iterable<String>.empty();
    for (final id in b) {
      if (friendIds.contains(id)) return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final supabase = Supabase.instance.client;
    final friendIds = context
        .watch<FriendProvider>()
        .friends
        .map((f) => f.friendId)
        .where((id) => id.isNotEmpty)
        .toSet();

    return Scaffold(
      backgroundColor: ModernTheme.ivory,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: ModernTheme.indochinaGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: ModernTheme.elevatedShadow,
                  border: Border.all(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.sports_tennis_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'SÃ¢n Ä‘áº¥u áº£o',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    _FilterChip(
                      label: 'Táº¥t cáº£',
                      selected: _filter == _CourtHubFilter.all,
                      onTap: () =>
                          setState(() => _filter = _CourtHubFilter.all),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Báº¡n bÃ¨',
                      selected: _filter == _CourtHubFilter.friends,
                      onTap: () =>
                          setState(() => _filter = _CourtHubFilter.friends),
                    ),
                    const SizedBox(width: 8),
                    _FilterChip(
                      label: 'Gáº§n báº¡n',
                      selected: _filter == _CourtHubFilter.near,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Cáº§n dá»¯ liá»‡u vá»‹ trÃ­ sÃ¢n (court_id/lat/lng) Ä‘á»ƒ lá»c â€œGáº§n báº¡nâ€.',
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Tráº­n Ä‘áº¥u Ä‘ang diá»…n ra',
                style: TextStyle(
                  color: ModernTheme.mossGreen,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: supabase
                      .from('court_sessions')
                      .stream(primaryKey: ['id']).order('id'),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Center(
                        child: Text(
                          'KhÃ´ng táº£i Ä‘Æ°á»£c danh sÃ¡ch sÃ¢n Ä‘áº¥u áº£o (Realtime).',
                          style: TextStyle(
                            color: ModernTheme.text500,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    var rows = (snap.data ?? const [])
                        .where((r) =>
                            (r['match_status']?.toString().toLowerCase() ??
                                'playing') !=
                            'finished')
                        .toList();

                    if (_filter == _CourtHubFilter.friends) {
                      rows = rows
                          .where((r) => _hasAnyFriendInSession(r, friendIds))
                          .toList();
                    }

                    if (rows.isEmpty) {
                      return Center(
                        child: Text(
                          _filter == _CourtHubFilter.friends
                              ? 'ChÆ°a cÃ³ sÃ¢n nÃ o cÃ³ báº¡n bÃ¨ Ä‘ang chÆ¡i.'
                              : 'ChÆ°a cÃ³ tráº­n nÃ o Ä‘ang diá»…n ra.',
                          style: TextStyle(
                            color: ModernTheme.text500,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 14),
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final r = rows[i];
                        final id = r['id']?.toString() ?? '';
                        final scoreA = (r['score_a'] as num?)?.toInt() ?? 0;
                        final scoreB = (r['score_b'] as num?)?.toInt() ?? 0;
                        final win = (r['winning_score'] as num?)?.toInt() ?? 11;
                        final a = (r['team_a'] as List?)
                                ?.where((e) => e != null)
                                .length ??
                            0;
                        final b = (r['team_b'] as List?)
                                ?.where((e) => e != null)
                                .length ??
                            0;
                        final waiting = (r['waiting_list'] as List?)
                                ?.where((e) => e != null)
                                .length ??
                            0;

                        return InkWell(
                          onTap: () {
                            if (id.isEmpty) return;
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    BookingDetailScreen(sessionId: id),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: ModernTheme.goldAccent
                                    .withValues(alpha: 0.2),
                              ),
                              boxShadow: ModernTheme.cardShadow,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: ModernTheme.mossGreen
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: ModernTheme.goldAccent
                                          .withValues(alpha: 0.35),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.scoreboard_rounded,
                                    color: ModernTheme.mossGreen,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        id.length > 8
                                            ? 'LÆ°á»£t chÆ¡i Â· ${id.substring(0, 8)}'
                                            : 'LÆ°á»£t chÆ¡i Â· $id',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Äá»™i A: $a/4 Â· Äá»™i B: $b/4 Â· Chá»: $waiting',
                                        style: TextStyle(
                                          color: ModernTheme.text500,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ModernTheme.mossGreen,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Text(
                                    '$scoreA-$scoreB\n/$win',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: ModernTheme.goldAccent,
                                      fontWeight: FontWeight.w900,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? ModernTheme.goldAccent.withValues(alpha: 0.25)
        : Colors.white.withValues(alpha: 0.14);
    final border = selected
        ? Colors.white.withValues(alpha: 0.5)
        : Colors.white.withValues(alpha: 0.35);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
