import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/court_session_model.dart';
import '../../logic/court_session_provider.dart';

class PickleballCourtWidget extends StatelessWidget {
  final CourtSessionModel session;
  final Map<String, Map<String, dynamic>> profilesById;
  final String? currentUserId;

  final Future<void> Function(CourtSessionSide side, int index) onSlotTap;
  final Future<void> Function() onUmpireTap;

  const PickleballCourtWidget({
    super.key,
    required this.session,
    required this.profilesById,
    required this.currentUserId,
    required this.onSlotTap,
    required this.onUmpireTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final h = c.maxHeight;
      final padding = 12.0;
      final queueHeight = math.min(92.0, math.max(76.0, h * 0.18));

      final courtRect = Rect.fromLTWH(
        padding,
        padding,
        w - padding * 2,
        h - padding * 2 - queueHeight,
      );

      final slotSize = math.min(62.0,
          math.max(44.0, math.min(courtRect.width, courtRect.height) * 0.14));
      final queueSize = math.min(52.0, math.max(40.0, slotSize * 0.85));

      final slotCentersTop = _slotCentersRow(
        courtRect: courtRect,
        y: courtRect.top + courtRect.height * 0.22,
      );
      final slotCentersBottom = _slotCentersRow(
        courtRect: courtRect,
        y: courtRect.top + courtRect.height * 0.72,
      );

      final umpireCenter = Offset(
        courtRect.left + courtRect.width * 0.93,
        courtRect.top + courtRect.height * 0.49,
      );

      final queueTop = courtRect.bottom + 10;
      final queueLeft = courtRect.left;
      final queueGap = 10.0;
      final maxQueueVisible = math.max(
        1,
        ((courtRect.width + queueGap) / (queueSize + queueGap)).floor() - 1,
      );
      final waitingVisible = session.waitingList.take(maxQueueVisible).toList();
      final waitingOverflow =
          session.waitingList.length - waitingVisible.length;

      final allTokens = <_TokenTarget>[];

      void addSlotTokens(
          CourtSessionSide side, List<String?> team, List<Offset> centers) {
        for (var i = 0; i < 4; i++) {
          final id = team[i];
          if (id == null || id.isEmpty) continue;
          allTokens.add(_TokenTarget(
            userId: id,
            rect: _rectFromCenter(centers[i], slotSize),
            kind: _TokenKind.player,
          ));
        }
      }

      addSlotTokens(CourtSessionSide.teamA, session.teamA, slotCentersTop);
      addSlotTokens(CourtSessionSide.teamB, session.teamB, slotCentersBottom);

      if (session.umpireId != null && session.umpireId!.isNotEmpty) {
        allTokens.add(_TokenTarget(
          userId: session.umpireId!,
          rect: _rectFromCenter(umpireCenter, slotSize),
          kind: _TokenKind.umpire,
        ));
      }

      for (var i = 0; i < waitingVisible.length; i++) {
        final id = waitingVisible[i];
        final x = queueLeft + i * (queueSize + queueGap);
        final center = Offset(x + queueSize / 2, queueTop + queueSize / 2);
        allTokens.add(_TokenTarget(
          userId: id,
          rect: _rectFromCenter(center, queueSize),
          kind: _TokenKind.queue,
          queueIndex: i,
        ));
      }

      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fromRect(
            rect: courtRect,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: ModernTheme.indochinaGradient,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: ModernTheme.goldAccent.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                boxShadow: ModernTheme.elevatedShadow,
              ),
              child: CustomPaint(
                painter: _CourtPainter(
                  lineColor: Colors.white.withValues(alpha: 0.75),
                  netColor: Colors.white.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),

          // Empty slots (+)
          for (var i = 0; i < 4; i++)
            if (session.teamA[i] == null)
              _PlusSlot(
                rect: _rectFromCenter(slotCentersTop[i], slotSize),
                onTap: () => onSlotTap(CourtSessionSide.teamA, i),
              ),
          for (var i = 0; i < 4; i++)
            if (session.teamB[i] == null)
              _PlusSlot(
                rect: _rectFromCenter(slotCentersBottom[i], slotSize),
                onTap: () => onSlotTap(CourtSessionSide.teamB, i),
              ),

          // Umpire slot (chair)
          _UmpireSlot(
            rect: _rectFromCenter(umpireCenter, slotSize),
            occupied: session.umpireId != null,
            onTap: onUmpireTap,
          ),

          // Animated tokens (players + queue + umpire)
          for (final t in allTokens)
            AnimatedPositioned(
              key: ValueKey('token:${t.userId}'),
              duration: const Duration(milliseconds: 520),
              curve: Curves.easeOutCubic,
              left: t.rect.left,
              top: t.rect.top,
              width: t.rect.width,
              height: t.rect.height,
              child: _AvatarToken(
                userId: t.userId,
                profile: profilesById[t.userId],
                highlight: t.userId == currentUserId,
                badgeText: t.kind == _TokenKind.queue
                    ? '#${(t.queueIndex ?? 0) + 1}'
                    : null,
                cornerIcon: t.kind == _TokenKind.umpire
                    ? Icons.chair_alt_rounded
                    : null,
              ),
            ),

          // Queue tray
          Positioned(
            left: courtRect.left,
            right: courtRect.left,
            top: courtRect.bottom + 4,
            child: Container(
              height: queueHeight - 8,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
              ),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.queue_rounded,
                            size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          'Waiting',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      session.waitingList.isEmpty
                          ? 'Chưa có ai trong hàng chờ'
                          : '${session.waitingList.length} người đang chờ',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (waitingOverflow > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22)),
                      ),
                      child: Text(
                        '+$waitingOverflow',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );
    });
  }

  static List<Offset> _slotCentersRow({
    required Rect courtRect,
    required double y,
  }) {
    const xs = [0.18, 0.38, 0.62, 0.82];
    return xs
        .map((t) => Offset(courtRect.left + courtRect.width * t, y))
        .toList();
  }

  static Rect _rectFromCenter(Offset c, double size) =>
      Rect.fromLTWH(c.dx - size / 2, c.dy - size / 2, size, size);
}

enum _TokenKind { player, queue, umpire }

class _TokenTarget {
  final String userId;
  final Rect rect;
  final _TokenKind kind;
  final int? queueIndex;
  const _TokenTarget({
    required this.userId,
    required this.rect,
    required this.kind,
    this.queueIndex,
  });
}

class _PlusSlot extends StatelessWidget {
  final Rect rect;
  final Future<void> Function() onTap;
  const _PlusSlot({required this.rect, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async => onTap(),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
            ),
            child: const Center(
              child: Icon(Icons.add_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      ),
    );
  }
}

class _UmpireSlot extends StatelessWidget {
  final Rect rect;
  final bool occupied;
  final Future<void> Function() onTap;

  const _UmpireSlot({
    required this.rect,
    required this.occupied,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async => onTap(),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: occupied
                  ? Colors.transparent
                  : Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
            ),
            child: Center(
              child: Icon(
                Icons.chair_alt_rounded,
                color: Colors.white.withValues(alpha: occupied ? 0.0 : 0.95),
                size: 22,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarToken extends StatelessWidget {
  final String userId;
  final Map<String, dynamic>? profile;
  final bool highlight;
  final String? badgeText;
  final IconData? cornerIcon;

  const _AvatarToken({
    required this.userId,
    required this.profile,
    required this.highlight,
    this.badgeText,
    this.cornerIcon,
  });

  @override
  Widget build(BuildContext context) {
    final name = (profile?['display_name'] as String?)?.trim();
    final avatarUrl = (profile?['avatar_url'] as String?)?.trim();
    final initials = _initials(name ?? userId);

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: highlight
            ? ModernTheme.glowShadow(ModernTheme.goldAccent, intensity: 0.55)
            : [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 10,
                    offset: const Offset(0, 6))
              ],
        border: Border.all(
          color: highlight
              ? ModernTheme.goldAccent
              : Colors.white.withValues(alpha: 0.5),
          width: highlight ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                image: (avatarUrl != null && avatarUrl.isNotEmpty)
                    ? DecorationImage(
                        image: NetworkImage(avatarUrl), fit: BoxFit.cover)
                    : null,
              ),
              child: (avatarUrl == null || avatarUrl.isEmpty)
                  ? Center(
                      child: Text(
                        initials,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w900),
                      ),
                    )
                  : null,
            ),
          ),
          if (badgeText != null)
            Positioned(
              left: 0,
              top: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badgeText!,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 10),
                ),
              ),
            ),
          if (cornerIcon != null)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: ModernTheme.goldAccent.withValues(alpha: 0.92),
                  shape: BoxShape.circle,
                ),
                child: Icon(cornerIcon, size: 14, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }

  static String _initials(String s) {
    final parts = s.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.isNotEmpty ? parts.first.substring(0, 1) : '';
    final last = (parts.length > 1 && parts.last.isNotEmpty)
        ? parts.last.substring(0, 1)
        : '';
    return (first + last).toUpperCase();
  }
}

class _CourtPainter extends CustomPainter {
  final Color lineColor;
  final Color netColor;
  const _CourtPainter({required this.lineColor, required this.netColor});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..color = lineColor
      ..strokeWidth = 2;

    final net = Paint()
      ..style = PaintingStyle.stroke
      ..color = netColor
      ..strokeWidth = 2;

    final r = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(18));
    canvas.drawRRect(rr, p);

    // Net line
    final netY = size.height * 0.5;
    canvas.drawLine(Offset(r.left, netY), Offset(r.right, netY), net);

    // Service boxes (simple retro grid)
    final midX = size.width * 0.5;
    canvas.drawLine(
        Offset(midX, r.top), Offset(midX, r.bottom), p..strokeWidth = 1.6);

    final topServiceY = r.top + r.height * 0.25;
    final bottomServiceY = r.top + r.height * 0.75;
    canvas.drawLine(
        Offset(r.left, topServiceY), Offset(r.right, topServiceY), p);
    canvas.drawLine(
        Offset(r.left, bottomServiceY), Offset(r.right, bottomServiceY), p);

    // Soft “retro glow” dots at corners
    final dot = Paint()
      ..style = PaintingStyle.fill
      ..color = Colors.white.withValues(alpha: 0.35);
    const dotR = 3.0;
    canvas.drawCircle(Offset(r.left, r.top), dotR, dot);
    canvas.drawCircle(Offset(r.right, r.top), dotR, dot);
    canvas.drawCircle(Offset(r.left, r.bottom), dotR, dot);
    canvas.drawCircle(Offset(r.right, r.bottom), dotR, dot);
  }

  @override
  bool shouldRepaint(covariant _CourtPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor ||
        oldDelegate.netColor != netColor;
  }
}
