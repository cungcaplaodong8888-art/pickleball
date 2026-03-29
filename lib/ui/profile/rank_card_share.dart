import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:screenshot/screenshot.dart';
import 'package:confetti/confetti.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/rank_system.dart';

// ── Entry point: Show Rank Card Share Sheet ───────────────────────
Future<void> showRankCardSheet(
  BuildContext context, {
  required String userId,
  required String displayName,
  required String? avatarUrl,
  required int elo,
  required int wins,
  required int winStreak,
  bool isRankUp = false, // triggers confetti
}) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => RankCardShareSheet(
      userId: userId,
      displayName: displayName,
      avatarUrl: avatarUrl,
      elo: elo,
      wins: wins,
      winStreak: winStreak,
      isRankUp: isRankUp,
    ),
  );
}

// ── Share Sheet ───────────────────────────────────────────────────
class RankCardShareSheet extends StatefulWidget {
  final String userId, displayName;
  final String? avatarUrl;
  final int elo, wins, winStreak;
  final bool isRankUp;

  const RankCardShareSheet({
    super.key,
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.elo,
    required this.wins,
    required this.winStreak,
    this.isRankUp = false,
  });

  @override
  State<RankCardShareSheet> createState() => _RankCardShareSheetState();
}

class _RankCardShareSheetState extends State<RankCardShareSheet> {
  final _screenshotCtrl = ScreenshotController();
  late final ConfettiController _confettiCtrl;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _confettiCtrl =
        ConfettiController(duration: const Duration(seconds: 4));
    if (widget.isRankUp) {
      Future.delayed(const Duration(milliseconds: 400), () {
        if (mounted) _confettiCtrl.play();
      });
    }
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final imageBytes = await _screenshotCtrl.capture(pixelRatio: 3.0);
      if (imageBytes == null) return;

      final dir = await getTemporaryDirectory();
      final file =
          File('${dir.path}/pickleball_rank_${widget.userId}.png');
      await file.writeAsBytes(imageBytes);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: '🏓 Xem hạng của tôi trên Pickleball App!\n#PickleballVN #${RankSystem.getRankName(widget.elo)}',
      );
    } catch (e) {
      debugPrint('[RankShare] $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tier = RankSystem.getTier(widget.elo);

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // Bottom sheet content
        Container(
          decoration: const BoxDecoration(
            color: Color(0xFF0D1B2A),
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.isRankUp
                    ? '🎉 Chúc mừng thăng hạng!'
                    : '🏆 Thẻ Hạng Của Bạn',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                widget.isRankUp
                    ? 'Chia sẻ khoảnh khắc vinh quang này!'
                    : 'Xem trước và chia sẻ thẻ hạng của bạn',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 20),

              // Rank card preview (captured for sharing)
              Screenshot(
                controller: _screenshotCtrl,
                child: RankCardWidget(
                  displayName: widget.displayName,
                  avatarUrl: widget.avatarUrl,
                  elo: widget.elo,
                  wins: widget.wins,
                  winStreak: widget.winStreak,
                ),
              ),

              const SizedBox(height: 24),

              // Action buttons
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 16),
                    label: const Text('Đóng'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white54,
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _sharing ? null : _share,
                    icon: _sharing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.share_rounded, size: 18),
                    label: Text(_sharing ? 'Đang xử lý...' : 'Chia Sẻ Ngay'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tier.color,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ]),
            ],
          ),
        ),

        // Confetti cannon (rank-up)
        if (widget.isRankUp)
          Positioned(
            top: 0,
            child: ConfettiWidget(
              confettiController: _confettiCtrl,
              blastDirectionality: BlastDirectionality.explosive,
              numberOfParticles: 30,
              maxBlastForce: 20,
              minBlastForce: 5,
              emissionFrequency: 0.05,
              colors: [
                tier.color,
                Colors.white,
                Colors.yellow,
                Colors.orange,
              ],
            ),
          ),
      ],
    );
  }
}

// ── Rank Card Widget (the shareable card) ─────────────────────────
class RankCardWidget extends StatelessWidget {
  final String displayName;
  final String? avatarUrl;
  final int elo, wins, winStreak;

  const RankCardWidget({
    super.key,
    required this.displayName,
    required this.avatarUrl,
    required this.elo,
    required this.wins,
    required this.winStreak,
  });

  @override
  Widget build(BuildContext context) {
    final tier = RankSystem.getTier(elo);
    final rankColor = tier.color;
    final rankName = tier.name;

    return Container(
      width: double.infinity,
      clipBehavior: Clip.hardEdge,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [
            const Color(0xFF0A0A0A),
            rankColor.withValues(alpha: 0.7),
            const Color(0xFF0A0A0A),
          ],
          stops: const [0.0, 0.5, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: rankColor.withValues(alpha: 0.4),
            blurRadius: 24,
            spreadRadius: 4,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background decorative circles
          Positioned(
            top: -40,
            right: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: rankColor.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            bottom: -60,
            left: -30,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: rankColor.withValues(alpha: 0.06),
              ),
            ),
          ),

          // Main content
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                // Top bar with app branding
                Row(
                  children: [
                    const Icon(Icons.sports_tennis,
                        color: Colors.white70, size: 18),
                    const SizedBox(width: 6),
                    const Text('PICKLEBALL APP',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 2)),
                    const Spacer(),
                    // Rank tier badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: rankColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: rankColor.withValues(alpha: 0.6),
                            width: 1.5),
                      ),
                      child: Text(rankName.toUpperCase(),
                          style: TextStyle(
                              color: rankColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1)),
                    ),
                  ],
                ),

                const SizedBox(height: 24),

                // Avatar with glowing border
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: rankColor.withValues(alpha: 0.6),
                        blurRadius: 20,
                        spreadRadius: 4,
                      ),
                    ],
                    border: Border.all(color: rankColor, width: 3),
                  ),
                  child: CircleAvatar(
                    radius: 52,
                    backgroundImage: avatarUrl != null
                        ? CachedNetworkImageProvider(avatarUrl!)
                        : null,
                    backgroundColor:
                        rankColor.withValues(alpha: 0.2),
                    child: avatarUrl == null
                        ? Text(
                            displayName.isNotEmpty
                                ? displayName[0].toUpperCase()
                                : '?',
                            style: TextStyle(
                                fontSize: 38,
                                color: rankColor,
                                fontWeight: FontWeight.bold))
                        : null,
                  ),
                ),

                const SizedBox(height: 16),

                // Name
                Text(
                  displayName,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 8),

                // ELO big display
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '$elo',
                      style: TextStyle(
                          color: rankColor,
                          fontSize: 48,
                          fontWeight: FontWeight.w900,
                          height: 1),
                    ),
                    const SizedBox(width: 6),
                    const Text('ELO',
                        style: TextStyle(
                            color: Colors.white54,
                            fontSize: 16,
                            fontWeight: FontWeight.bold)),
                  ],
                ),

                const SizedBox(height: 20),

                // Stats row
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Row(
                    mainAxisAlignment:
                        MainAxisAlignment.spaceEvenly,
                    children: [
                      _StatChip(label: 'Thắng', value: '$wins',
                          color: Colors.green),
                      _VertDivider(),
                      _StatChip(
                          label: 'Win Streak',
                          value: winStreak > 0
                              ? '🔥 $winStreak'
                              : '$winStreak',
                          color: winStreak >= 3
                              ? Colors.orange
                              : Colors.white70),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Footer slogan
                Text(
                  'Thách đấu tôi tại Pickleball App!',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 12,
                      fontStyle: FontStyle.italic),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label, value;
  final Color color;
  const _StatChip(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Column(children: [
        Text(value,
            style: TextStyle(
                color: color,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
        const SizedBox(height: 2),
        Text(label,
            style: const TextStyle(
                color: Colors.white54, fontSize: 11)),
      ]);
}

class _VertDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
      width: 1, height: 40, color: Colors.white.withValues(alpha: 0.12));
}
