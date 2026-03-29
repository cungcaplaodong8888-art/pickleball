import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/leaderboard_provider.dart';
import '../../utils/tier_helper.dart';
import '../widgets/tier_badge.dart';

class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D1A),
      appBar: AppBar(
        title: const Text('🏆 Bảng Xếp Hạng',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF12122A),
        elevation: 0,
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Consumer<LeaderboardProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && provider.topPlayers.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (provider.error != null && provider.topPlayers.isEmpty) {
            return Center(child: Text('Lỗi: ${provider.error}',
                style: const TextStyle(color: Colors.white70)));
          }

          if (provider.topPlayers.isEmpty) {
            return const Center(
              child: Text('Chưa có dữ liệu xếp hạng',
                  style: TextStyle(color: Colors.grey, fontSize: 16)),
            );
          }

          return RefreshIndicator(
            onRefresh: () => provider.fetchLeaderboard(),
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              itemCount: provider.topPlayers.length,
              itemBuilder: (context, index) {
                final player = provider.topPlayers[index];
                final rank = index + 1;
                return _RankCard(rank: rank, player: player);
              },
            ),
          );
        },
      ),
    );
  }
}

class _RankCard extends StatelessWidget {
  final int rank;
  final dynamic player;

  const _RankCard({required this.rank, required this.player});

  Color _getRankBorderColor() {
    if (rank == 1) return const Color(0xFFFFD700);
    if (rank == 2) return const Color(0xFFC0C0C0);
    if (rank == 3) return const Color(0xFFCD7F32);
    return Colors.transparent;
  }

  @override
  Widget build(BuildContext context) {
    final xp = player.xpTotal as int? ?? 0;
    final tier = TierHelper.getTier(xp);
    final isTop3 = rank <= 3;
    final rankBorderColor = _getRankBorderColor();

    // Glow colors for premium tiers
    final bool isEmerald = tier == PlayerTier.emerald;
    final bool isDiamond = tier == PlayerTier.diamond;
    final bool hasGlow = isEmerald || isDiamond;
    final Color glowColor = isDiamond
        ? const Color(0xFF007FFF) // Electric Blue
        : const Color(0xFF39FF14); // Neon Green

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasGlow
              ? glowColor.withValues(alpha: 0.7)
              : isTop3
                  ? rankBorderColor
                  : Colors.white12,
          width: hasGlow ? 1.5 : isTop3 ? 2 : 1,
        ),
        boxShadow: hasGlow
            ? [
                BoxShadow(
                  color: glowColor.withValues(alpha: 0.25),
                  blurRadius: 18,
                  spreadRadius: 2,
                  offset: const Offset(0, 0),
                ),
              ]
            : isTop3
                ? [
                    BoxShadow(
                      color: rankBorderColor.withValues(alpha: 0.3),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    )
                  ]
                : [],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: SizedBox(
          width: 40,
          child: isTop3
              ? Icon(Icons.emoji_events_rounded, color: rankBorderColor, size: 30)
              : Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    shape: BoxShape.circle,
                  ),
                  child: Text('#$rank',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: Colors.white70)),
                ),
        ),
        title: _GlowText(
          text: player.displayName ?? 'Người chơi',
          glowColor: hasGlow ? glowColor : null,
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4.0),
          child: TierBadge(xp: xp, size: 15, showLabel: true),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '$xp XP',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 17,
                color: hasGlow
                    ? glowColor
                    : isTop3
                        ? rankBorderColor
                        : ModernTheme.brand,
                shadows: hasGlow
                    ? [Shadow(color: glowColor.withValues(alpha: 0.8), blurRadius: 8)]
                    : null,
              ),
            ),
            if (player.wins != null)
              Text(
                '${player.wins} thắng',
                style: const TextStyle(
                    fontSize: 11,
                    color: Colors.white54,
                    fontWeight: FontWeight.w600),
              ),
          ],
        ),
      ),
    );
  }
}

/// Renders player name with optional neon glow effect for Emerald/Diamond
class _GlowText extends StatelessWidget {
  final String text;
  final Color? glowColor;

  const _GlowText({required this.text, this.glowColor});

  @override
  Widget build(BuildContext context) {
    final hasGlow = glowColor != null;
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w800,
        fontSize: 16,
        color: hasGlow ? glowColor : Colors.white,
        shadows: hasGlow
            ? [
                Shadow(color: glowColor!.withValues(alpha: 0.9), blurRadius: 6),
                Shadow(color: glowColor!.withValues(alpha: 0.6), blurRadius: 14),
              ]
            : null,
      ),
    );
  }
}
