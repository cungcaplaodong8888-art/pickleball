import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/court_session_provider.dart';
import '../widgets/pickleball_court_widget.dart';

class BookingDetailScreen extends StatefulWidget {
  final String sessionId;
  final String? courtName;

  const BookingDetailScreen({
    super.key,
    required this.sessionId,
    this.courtName,
  });

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

enum _Winner { none, teamA, teamB }

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  Timer? _autoResetTimer;
  _Winner _winner = _Winner.none;
  bool _overlayVisible = false;

  @override
  void dispose() {
    _autoResetTimer?.cancel();
    super.dispose();
  }

  void _handleWinner({
    required _Winner nextWinner,
    required bool isUmpire,
    required CourtSessionProvider sessionProv,
    required String? myId,
  }) {
    if (nextWinner == _winner) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      setState(() {
        _winner = nextWinner;
        _overlayVisible = nextWinner != _Winner.none;
      });

      _autoResetTimer?.cancel();
      if (isUmpire && nextWinner != _Winner.none && myId != null) {
        _autoResetTimer = Timer(const Duration(seconds: 5), () async {
          try {
            await sessionProv.finishMatchAndRotateQueue(userId: myId);
          } catch (_) {}
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final myId = context.watch<AuthProvider>().user?.id;

    return ChangeNotifierProvider(
      create: (_) => CourtSessionProvider(sessionId: widget.sessionId)..init(),
      child: Scaffold(
        backgroundColor: ModernTheme.ivory,
        appBar: AppBar(
          backgroundColor: ModernTheme.ivory,
          foregroundColor: ModernTheme.mossGreen,
          elevation: 0,
          title: Text(
            widget.courtName?.isNotEmpty == true
                ? 'Sân đấu ảo · ${widget.courtName}'
                : 'Sân đấu ảo',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Consumer<CourtSessionProvider>(
              builder: (context, sessionProv, _) {
                final session = sessionProv.session;

                if (sessionProv.isLoading && session == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (sessionProv.error != null && session == null) {
                  return Center(
                    child: Text(
                      'Không thể tải phiên sân: ${sessionProv.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: ModernTheme.error,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }
                if (session == null) return const SizedBox.shrink();

                final isUmpire = myId != null && sessionProv.isUmpire(myId);
                final inWaiting =
                    myId != null && session.waitingList.contains(myId);
                final inSession = myId != null && sessionProv.isInSession(myId);

                final winningScore =
                    session.winningScore <= 0 ? 11 : session.winningScore;
                final nextWinner = session.scoreA >= winningScore
                    ? _Winner.teamA
                    : (session.scoreB >= winningScore
                        ? _Winner.teamB
                        : _Winner.none);

                _handleWinner(
                    nextWinner: nextWinner,
                    isUmpire: isUmpire,
                    sessionProv: sessionProv,
                    myId: myId);

                Future<void> handleSlotTap(
                    CourtSessionSide side, int index) async {
                  if (myId == null) return;
                  try {
                    final team = side == CourtSessionSide.teamA
                        ? session.teamA
                        : session.teamB;
                    final occupant = team[index];
                    if (occupant == null) {
                      await sessionProv.joinSlot(
                          userId: myId, side: side, index: index);
                    } else if (occupant == myId) {
                      await sessionProv.leaveSlot(
                          userId: myId, side: side, index: index);
                    } else {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Slot đã có người.')),
                        );
                      }
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  }
                }

                Future<void> handleUmpireTap() async {
                  if (myId == null) return;
                  try {
                    await sessionProv.toggleUmpire(userId: myId);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(e.toString())),
                      );
                    }
                  }
                }

                return Stack(
                  children: [
                    Column(
                      children: [
                        _ScoreboardCard(
                          scoreA: session.scoreA,
                          scoreB: session.scoreB,
                          winningScore: winningScore,
                          isUmpire: isUmpire,
                          onIncA: () async {
                            if (myId == null) return;
                            await sessionProv.incrementScoreA(userId: myId);
                          },
                          onDecA: () => sessionProv.setScoreA(
                              session.scoreA > 0 ? session.scoreA - 1 : 0),
                          onIncB: () async {
                            if (myId == null) return;
                            await sessionProv.incrementScoreB(userId: myId);
                          },
                          onDecB: () => sessionProv.setScoreB(
                              session.scoreB > 0 ? session.scoreB - 1 : 0),
                          onReset: () => sessionProv.resetScores(
                              winningScore: winningScore),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.55),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: ModernTheme.goldAccent
                                  .withValues(alpha: 0.25),
                            ),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline,
                                  color: ModernTheme.mossGreen, size: 18),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Chạm (+) để vào đúng vị trí. Nếu sân đủ người, hãy tham gia hàng chờ.',
                                  style: TextStyle(
                                    color: ModernTheme.text700,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: PickleballCourtWidget(
                            session: session,
                            profilesById: sessionProv.profilesById,
                            currentUserId: myId,
                            onSlotTap: handleSlotTap,
                            onUmpireTap: handleUmpireTap,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: (myId == null)
                                  ? ElevatedButton.icon(
                                      onPressed: null,
                                      icon: const Icon(Icons.lock_outline),
                                      label: const Text('Chưa đăng nhập'),
                                    )
                                  : (!inSession)
                                      ? ElevatedButton.icon(
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                ModernTheme.mossGreen,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 14),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                          ),
                                          onPressed: () async {
                                            try {
                                              await sessionProv.joinWaiting(
                                                  userId: myId);
                                            } catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                      content:
                                                          Text(e.toString())),
                                                );
                                              }
                                            }
                                          },
                                          icon: const Icon(Icons.queue_rounded),
                                          label:
                                              const Text('Tham gia hàng chờ'),
                                        )
                                      : inWaiting
                                          ? OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 14),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                                side: BorderSide(
                                                  color: ModernTheme.mossGreen
                                                      .withValues(alpha: 0.55),
                                                ),
                                              ),
                                              onPressed: () async {
                                                try {
                                                  await sessionProv
                                                      .leaveWaiting(
                                                          userId: myId);
                                                } catch (e) {
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      SnackBar(
                                                          content: Text(
                                                              e.toString())),
                                                    );
                                                  }
                                                }
                                              },
                                              icon: const Icon(
                                                  Icons.exit_to_app_rounded),
                                              label: const Text('Rời hàng chờ'),
                                            )
                                          : OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 14),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                                side: BorderSide(
                                                  color: ModernTheme.goldAccent
                                                      .withValues(alpha: 0.55),
                                                ),
                                              ),
                                              onPressed: () async {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                          'Bạn đã ở trên sân. Chạm avatar của bạn để rời slot.'),
                                                    ),
                                                  );
                                                }
                                              },
                                              icon: const Icon(
                                                  Icons.sports_tennis_rounded),
                                              label:
                                                  const Text('Đang trên sân'),
                                            ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (isUmpire)
                          Text(
                            'Trọng tài có thể bấm (+) để cập nhật điểm theo realtime.',
                            style: TextStyle(
                                color: ModernTheme.text500,
                                fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                    if (_overlayVisible && _winner != _Winner.none)
                      Positioned.fill(
                        child: _WinOverlay(winner: _winner),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreboardCard extends StatelessWidget {
  final int scoreA;
  final int scoreB;
  final int winningScore;
  final bool isUmpire;
  final Future<void> Function() onIncA;
  final Future<void> Function() onDecA;
  final Future<void> Function() onIncB;
  final Future<void> Function() onDecB;
  final Future<void> Function() onReset;

  const _ScoreboardCard({
    required this.scoreA,
    required this.scoreB,
    required this.winningScore,
    required this.isUmpire,
    required this.onIncA,
    required this.onDecA,
    required this.onIncB,
    required this.onDecB,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            ModernTheme.mossGreen,
            ModernTheme.mossGreen.withValues(alpha: 0.92),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: ModernTheme.goldAccent.withValues(alpha: 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: ModernTheme.mossGreen.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _ScoreSide(
              title: 'Đội A',
              color: ModernTheme.mossGreen,
              score: scoreA,
              isUmpire: isUmpire,
              onInc: onIncA,
              onDec: onDecA,
            ),
          ),
          Container(
            width: 1,
            height: 54,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: Colors.white.withValues(alpha: 0.28),
          ),
          Expanded(
            child: _ScoreSide(
              title: 'Đội B',
              color: ModernTheme.goldAccent,
              score: scoreB,
              isUmpire: isUmpire,
              onInc: onIncB,
              onDec: onDecB,
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: ModernTheme.goldAccent.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  'Thắng: $winningScore',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (isUmpire)
                IconButton(
                  tooltip: 'Reset điểm',
                  onPressed: () async => onReset(),
                  icon: const Icon(Icons.restart_alt_rounded,
                      color: Colors.white),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScoreSide extends StatelessWidget {
  final String title;
  final Color color;
  final int score;
  final bool isUmpire;
  final Future<void> Function() onInc;
  final Future<void> Function() onDec;

  const _ScoreSide({
    required this.title,
    required this.color,
    required this.score,
    required this.isUmpire,
    required this.onInc,
    required this.onDec,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            shape: BoxShape.circle,
            border: Border.all(
              color: ModernTheme.goldAccent.withValues(alpha: 0.55),
            ),
          ),
          child: Icon(Icons.sports_tennis_rounded,
              color: ModernTheme.goldAccent, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '$score',
                style: const TextStyle(
                  fontSize: 48,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.goldAccent,
                ),
              ),
            ],
          ),
        ),
        if (isUmpire) ...[
          IconButton(
            tooltip: 'Giảm',
            onPressed: () async => onDec(),
            icon: const Icon(Icons.remove_circle_outline, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Tăng (+)',
            onPressed: () async => onInc(),
            icon: const Icon(Icons.add_circle_outline, color: Colors.white),
          ),
        ],
      ],
    );
  }
}

class _WinOverlay extends StatelessWidget {
  final _Winner winner;
  const _WinOverlay({required this.winner});

  @override
  Widget build(BuildContext context) {
    final text =
        winner == _Winner.teamA ? 'Đội A chiến thắng!' : 'Đội B chiến thắng!';
    final color = winner == _Winner.teamA
        ? ModernTheme.mossGreen
        : ModernTheme.goldAccent;

    return Container(
      color: Colors.black.withValues(alpha: 0.55),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          margin: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: ModernTheme.ivory,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: color.withValues(alpha: 0.7), width: 2),
            boxShadow: ModernTheme.elevatedShadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.emoji_events_rounded, color: color, size: 42),
              const SizedBox(height: 10),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: ModernTheme.text900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Sân sẽ tự làm mới sau 5 giây...',
                style: TextStyle(
                    color: ModernTheme.text500, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
