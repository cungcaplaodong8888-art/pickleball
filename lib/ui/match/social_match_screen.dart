import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/match_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';
import 'payment_qr_popup.dart';

class SocialMatchScreen extends StatefulWidget {
  final String matchId;

  const SocialMatchScreen({super.key, required this.matchId});

  @override
  State<SocialMatchScreen> createState() => _SocialMatchScreenState();
}

class _SocialMatchScreenState extends State<SocialMatchScreen> {
  bool _isLoading = true;
  bool _isSubmitting = false;
  MatchModel? _loadedMatch;
  Timer? _timer;
  Duration? _remaining;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      context.read<MatchProvider>().subscribeToMatches();
      _refresh();
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final match = _currentMatch;
      final matchTime = match?.matchTime;
      if (matchTime == null) return;
      final diff = matchTime.difference(DateTime.now());
      setState(() {
        _remaining = diff.isNegative ? Duration.zero : diff;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  MatchModel? get _currentMatch {
    final provider = context.read<MatchProvider>();
    final live = provider.openMatches.cast<MatchModel?>().firstWhere(
          (item) => item?.id == widget.matchId,
          orElse: () => null,
        );
    // Prioritize locally fetched match data to avoid global cache stale issues
    return _loadedMatch ?? live;
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _isLoading = true);
    final provider = context.read<MatchProvider>();
    try {
      await provider.checkAndExpireStaleSlots(widget.matchId);
    } catch (_) {}
    final match = await provider.fetchMatchById(widget.matchId);
    if (!mounted) return;
    setState(() {
      _loadedMatch = match;
      _isLoading = false;
    });
  }

  Future<void> _joinSlot(MatchModel match, int? slotNumber) async {
    final user = context.read<AuthProvider>().user;
    if (user == null) return;

    final provider = context.read<MatchProvider>();
    final (canJoin, reason) = provider.joinActionState(
      match,
      playerElo: user.eloRating,
      userId: user.id,
    );

    if (!canJoin) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_mapJoinReason(reason)),
          backgroundColor: Colors.orange.shade700,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final result = await provider.joinSocialMatch(
      matchId: widget.matchId,
      userId: user.id,
      slotNumber: slotNumber,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    final success = result['success'] == true;
    final rawMessage = result['message']?.toString() ?? '';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(sanitizeText(rawMessage).isEmpty ? 'Đã cập nhật trạng thái tham gia.' : sanitizeText(rawMessage)),
        backgroundColor: success ? ModernTheme.accentGreen : Colors.red.shade700,
      ),
    );

    if (success && result['status'] == 'main' && slotNumber != null) {
      await _showPaymentPopup(match, slotNumber);
    }

    await _refresh();
  }

  Future<void> _leaveMatch(MatchModel match) async {
    final userId = context.read<AuthProvider>().user?.id;
    if (userId == null) return;
    setState(() => _isSubmitting = true);
    final ok = await context.read<MatchProvider>().leaveMatch(match.id, userId);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã rời trận.' : 'Không thể rời trận lúc này.'),
      ),
    );
    if (ok) {
      await _refresh();
    }
  }

  Future<void> _showPaymentPopup(MatchModel match, int slotNumber) async {
    final currentUser = context.read<AuthProvider>().user;
    final submitted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PaymentQrPopup(
        matchId: match.id,
        courtName: sanitizeText(match.courtName).isEmpty
            ? 'Sân Pickleball'
            : sanitizeText(match.courtName),
        hostId: match.hostId,
        amount: match.pricePerSlot > 0 ? match.pricePerSlot : 100000.0,
        playerName: sanitizeText(currentUser?.displayName).isEmpty
            ? 'Người chơi'
            : sanitizeText(currentUser?.displayName),
        slotNumber: slotNumber,
        onSubmitted: currentUser == null
            ? null
            : () => context.read<MatchProvider>().submitSlotPayment(
                  match.id,
                  currentUser.id,
                ),
      ),
    );

    if (submitted == true) {
      await _refresh();
    }
  }

  String _mapJoinReason(String reason) {
    switch (reason) {
      case 'Đã đầy':
        return 'Trận đấu đã đầy.';
      case 'Đang diễn ra':
        return 'Trận đấu đang diễn ra, không thể tham gia.';
      case 'Chờ xác nhận':
        return 'Trận đấu đang chờ xác nhận kết quả.';
      case 'Đang tranh chấp':
        return 'Trận đấu đang trong trạng thái tranh chấp.';
      case 'Bạn đã tham gia':
      case 'Bạn đã ở trong trận này':
        return 'Bạn đã tham gia trận đấu này.';
      case 'Bạn đang ở trận khác':
        return 'Bạn đang tham gia trận khác. Hãy rời trận đó trước.';
      case 'Không phù hợp trình độ':
        return 'Trình độ hiện tại chưa phù hợp với trận này.';
      case 'Đã hủy':
        return 'Trận đấu đã hủy.';
      case 'Đã kết thúc':
        return 'Trận đấu đã kết thúc.';
      default:
        return reason.trim().isEmpty ? 'Không thể tham gia lúc này.' : sanitizeText(reason);
    }
  }

  String _formatDateTime(DateTime? value) {
    if (value == null) return 'Tự do';
    return DateFormat('dd/MM/yyyy HH:mm').format(value);
  }

  String _formatDuration(int minutes) {
    final hours = minutes ~/ 60;
    final mins = minutes % 60;
    if (hours <= 0) return '$mins phút';
    if (mins == 0) return '$hours giờ';
    return '$hours giờ $mins phút';
  }

  String _roomStatusLabel(String status) {
    return localizeMatchStatus(status).toUpperCase();
  }

  String _normalizeSlotStatus(String? rawStatus) {
    switch (rawStatus) {
      case 'main':
      case 'pending_payment':
      case 'confirmed':
      case 'payment_rejected':
      case 'waitlist':
        return rawStatus!;
      default:
        return 'main';
    }
  }

  Color _slotStatusColor(String status) {
    switch (status) {
      case 'confirmed':
        return AppColors.success;
      case 'pending_payment':
        return AppColors.warning;
      case 'payment_rejected':
        return Colors.redAccent;
      case 'waitlist':
        return AppColors.textMuted;
      case 'main':
      default:
        return AppColors.primary;
    }
  }

  Future<void> _confirmPayment(MatchModel match, String playerId) async {
    final ok = await context.read<MatchProvider>().confirmSlotPayment(match.id, playerId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã xác nhận thanh toán.' : 'Không thể xác nhận thanh toán.'),
      ),
    );
    if (ok) {
      await _refresh();
    }
  }

  Future<void> _rejectPayment(MatchModel match, String playerId) async {
    final ok = await context.read<MatchProvider>().rejectSlotPayment(match.id, playerId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã từ chối thanh toán.' : 'Không thể từ chối thanh toán.'),
      ),
    );
    if (ok) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final match = _currentMatch;
    if (_isLoading && match == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.textPrimary,
        ),
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primary),
        ),
      );
    }

    if (match == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: const Text('Phòng trận đấu'),
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: AppColors.textPrimary,
        ),
        body: Center(
          child: Text(
            'Trận đấu không tồn tại.',
            style: AppTextStyles.body.copyWith(color: AppColors.textMuted),
          ),
        ),
      );
    }

    final provider = context.watch<MatchProvider>();
    final currentUser = context.read<AuthProvider>().user;
    final canManageRoom = provider.canManageMatchForUser(match, currentUser?.id);
    final canStartRoom = provider.canStartMatch(match);

    final mainSlots = List<Map<String, dynamic>?>.filled(match.capacity + 1, null);
    final waitlist = <Map<String, dynamic>>[];

    for (final player in match.playerProfiles) {
      final status = player['status']?.toString() ?? 'main';
      final slotNumber = player['slot_number'] as int?;
      if (status == 'waitlist' || slotNumber == null) {
        waitlist.add(player);
      } else if (slotNumber >= 1 && slotNumber <= match.capacity) {
        mainSlots[slotNumber] = player;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Phòng trận đấu',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.surfaceL1,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.background, AppColors.surfaceMap],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildUserBanner(match, provider, currentUser?.id),
              _buildHeader(match),
              const SizedBox(height: 16),
              if (canManageRoom)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: canStartRoom
                          ? () async {
                              final ok = await provider.startMatch(match.id);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok ? 'Phòng đã bắt đầu.' : 'Chưa thể bắt đầu phòng.',
                                  ),
                                ),
                              );
                              if (ok) {
                                await _refresh();
                              }
                            }
                          : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Bắt đầu phòng'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        side: BorderSide(color: AppColors.primary),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 20),
              const _SectionTitle(
                icon: Icons.grid_view_rounded,
                label: 'Sơ đồ người chơi',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: List.generate(
                  match.capacity,
                  (index) => _buildSlotCard(
                    match: match,
                    slotNumber: index + 1,
                    occupant: mainSlots[index + 1],
                    canManageRoom: canManageRoom,
                    currentUserId: currentUser?.id,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _buildWaitlistSection(match, waitlist, canManageRoom, currentUser?.id),
              const SizedBox(height: 20),
              if (currentUser?.id != null &&
                  provider.getUserMatchStatus(match, currentUser!.id) != null)
                OutlinedButton.icon(
                  onPressed: _isSubmitting ? null : () => _leaveMatch(match),
                  icon: const Icon(Icons.exit_to_app_rounded),
                  label: const Text('Rời trận'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(MatchModel match) {
    final title = sanitizeMatchTitle(
      match.title,
      courtName: match.courtName,
      fallbackId: match.id,
    );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: AppDecorations.cardElevated,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _StatusPill(
                label: _roomStatusLabel(match.status),
                color: _statusColor(match.status),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _HeaderLine(
            icon: Icons.calendar_month_outlined,
            text: _formatDateTime(match.matchTime),
          ),
          const SizedBox(height: 8),
          _HeaderLine(
            icon: Icons.location_on_outlined,
            text: sanitizeText(match.courtName).isEmpty
                ? 'Đang cập nhật sân'
                : sanitizeText(match.courtName),
          ),
          const SizedBox(height: 8),
          _HeaderLine(
            icon: Icons.payments_outlined,
            text: '${formatCurrency(match.pricePerSlot)} / chỗ',
            highlight: true,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _InfoChip(
                icon: Icons.sports_tennis,
                label: localizeMatchType(match.matchType),
              ),
              _InfoChip(
                icon: Icons.star_outline_rounded,
                label: localizeSkillLevel(match.skillLevel),
              ),
              _InfoChip(
                icon: Icons.timelapse_outlined,
                label: _formatDuration(match.durationMinutes),
              ),
              _InfoChip(
                icon: Icons.verified_outlined,
                label: 'Cần ${match.minRequiredPlayers} người xác nhận',
              ),
            ],
          ),
          if (_remaining != null && match.matchTime != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
              decoration: AppDecorations.chipCyan,
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, color: AppColors.primary, size: 18),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _countdownLabel(_remaining!),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUserBanner(
    MatchModel match,
    MatchProvider provider,
    String? currentUserId,
  ) {
    if (currentUserId == null) {
      return const SizedBox.shrink();
    }

    final rawStatus = provider.getUserMatchStatus(match, currentUserId);
    if (rawStatus == null) {
      return const SizedBox.shrink();
    }

    final normalized = rawStatus.startsWith('waitlist_') ? 'waitlist' : rawStatus;
    String text;
    switch (normalized) {
      case 'main':
        text = 'Bạn chưa thanh toán phí giữ chỗ.';
        break;
      case 'pending_payment':
        text = 'Bạn đang chờ xác nhận thanh toán.';
        break;
      case 'confirmed':
        text = 'Bạn đã thanh toán thành công.';
        break;
      case 'waitlist':
        text = 'Bạn đang ở danh sách chờ.';
        break;
      default:
        text = 'Bạn đang tham gia trận này.';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _slotStatusColor(normalized).withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: _slotStatusColor(normalized).withValues(alpha: 0.38),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: _slotStatusColor(normalized)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: _slotStatusColor(normalized),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitlistSection(
    MatchModel match,
    List<Map<String, dynamic>> waitlist,
    bool canManageRoom,
    String? currentUserId,
  ) {
    final provider = context.read<MatchProvider>();
    final userStatus = currentUserId == null ? null : provider.getUserMatchStatus(match, currentUserId);
    final canJoinWaitlist = match.isFull &&
        userStatus == null &&
        !_isSubmitting &&
        match.status == 'open';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.base),
      decoration: AppDecorations.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.hourglass_bottom_rounded, color: Colors.white70),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Danh sách chờ',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              if (canJoinWaitlist)
                ElevatedButton.icon(
                  onPressed: () => _joinSlot(match, null),
                  icon: const Icon(Icons.queue_rounded, size: 18),
                  label: const Text('Vào hàng chờ'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (waitlist.isEmpty)
            const Text(
              'Chưa có người trong danh sách chờ.',
              style: TextStyle(color: Colors.white70),
            )
          else
            ...waitlist.asMap().entries.map(
              (entry) => _buildPlayerTile(
                match: match,
                player: entry.value,
                label: 'Vị trí chờ ${entry.key + 1}',
                canManageRoom: canManageRoom,
                currentUserId: currentUserId,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlotCard({
    required MatchModel match,
    required int slotNumber,
    required Map<String, dynamic>? occupant,
    required bool canManageRoom,
    required String? currentUserId,
  }) {
    final user = context.read<AuthProvider>().user;
    final provider = context.read<MatchProvider>();
    final (canJoin, reason) = provider.joinActionState(
      match,
      playerElo: user?.eloRating,
      userId: user?.id,
    );

    final isEmpty = occupant == null;
    final canClaim = isEmpty && canJoin && !_isSubmitting && match.status == 'open';

    if (isEmpty) {
      return GestureDetector(
        onTap: canClaim ? () => _joinSlot(match, slotNumber) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 156,
          padding: const EdgeInsets.all(AppSpacing.base),
          decoration: BoxDecoration(
            color: canClaim
                ? AppColors.primary.withValues(alpha: 0.10)
                : AppColors.divider,
            borderRadius: AppRadius.cardBR,
            border: Border.all(
              color: canClaim ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chỗ $slotNumber',
                style: AppTextStyles.cardTitle,
              ),
              const SizedBox(height: AppSpacing.sm + 2),
              Icon(
                canClaim ? Icons.add_circle_outline_rounded : Icons.lock_outline_rounded,
                color: canClaim ? AppColors.primary : AppColors.textDisabled,
                size: 30,
              ),
              const SizedBox(height: AppSpacing.sm + 2),
              Text(
                canClaim ? 'Tham gia' : _emptySlotLabel(match.status, reason),
                style: TextStyle(
                  color: canClaim ? AppColors.primary : AppColors.textMuted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: 156,
      child: _buildPlayerTile(
        match: match,
        player: occupant,
        label: 'Chỗ $slotNumber',
        canManageRoom: canManageRoom,
        currentUserId: currentUserId,
      ),
    );
  }

  Widget _buildPlayerTile({
    required MatchModel match,
    required Map<String, dynamic> player,
    required String label,
    required bool canManageRoom,
    required String? currentUserId,
  }) {
    final profile = player['profiles'] as Map<String, dynamic>?;
    final rawStatus = _normalizeSlotStatus(player['status']?.toString());
    final playerId = (player['user_id'] ?? profile?['id'])?.toString() ?? '';
    final displayName = sanitizeText(profile?['display_name']?.toString());
    final color = _slotStatusColor(rawStatus);
    final canConfirmPayment = canManageRoom && rawStatus == 'pending_payment' && playerId.isNotEmpty;
    final canReopenPayment = currentUserId == playerId && (rawStatus == 'main' || rawStatus == 'payment_rejected');

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.divider,
        borderRadius: AppRadius.cardBR,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: Colors.white10,
                backgroundImage: profile?['avatar_url'] != null
                    ? NetworkImage(profile!['avatar_url'].toString())
                    : null,
                child: profile?['avatar_url'] == null
                    ? const Icon(Icons.person_outline_rounded, color: Colors.white70)
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName.isEmpty ? label : displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusPill(
                          label: _slotStatusLabel(rawStatus),
                          color: color,
                        ),
                        Text(
                          label,
                          style: const TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (canReopenPayment)
                TextButton(
                  onPressed: () => _showPaymentPopup(
                    match,
                    player['slot_number'] as int? ?? 1,
                  ),
                  child: const Text('Đã chuyển khoản'),
                ),
              if (canConfirmPayment)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => _rejectPayment(match, playerId),
                      icon: const Icon(Icons.close, color: Colors.redAccent),
                      tooltip: 'Từ chối',
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: () => _confirmPayment(match, playerId),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: const Text('Xác nhận'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  String _emptySlotLabel(String matchStatus, String reason) {
    if (matchStatus != 'open') {
      return localizeMatchStatus(matchStatus);
    }
    switch (reason) {
      case 'Đang diễn ra':
      case 'Chờ xác nhận':
      case 'Đang tranh chấp':
      case 'Đã hủy':
      case 'Đã kết thúc':
        return reason;
      case 'Bạn đã ở trong trận này':
      case 'Bạn đã tham gia':
        return 'Đã tham gia';
      case 'Bạn đang ở trận khác':
        return 'Đang ở trận khác';
      case 'Không phù hợp trình độ':
        return 'Không phù hợp trình độ';
      case 'Đã đầy':
        return 'Đã đầy';
      default:
        return 'Chưa có người';
    }
  }

  String _slotStatusLabel(String status) {
    switch (status) {
      case 'main':
        return 'Chưa thanh toán';
      case 'pending_payment':
        return 'Chờ xác nhận';
      case 'confirmed':
        return 'Đã thanh toán';
      case 'payment_rejected':
        return 'Bị từ chối';
      case 'waitlist':
        return 'Danh sách chờ';
      default:
        return localizeSocialSlotStatus(status);
    }
  }

  String _countdownLabel(Duration duration) {
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final mins = duration.inMinutes.remainder(60);
    if (days > 0) return 'Bắt đầu sau $days ngày $hours giờ';
    if (hours > 0) return 'Bắt đầu sau $hours giờ $mins phút';
    return 'Bắt đầu sau ${duration.inMinutes} phút';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'completed':
        return AppColors.success;
      case 'cancelled':
        return AppColors.danger;
      case 'in_progress':
        return AppColors.warning;
      default:
        return AppColors.accent;
    }
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String label;

  const _SectionTitle({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: AppTextStyles.sectionTitle,
        ),
      ],
    );
  }
}

class _InfoChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2, vertical: AppSpacing.sm),
      decoration: AppDecorations.chipMuted,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: AppSpacing.sm - 2),
          Text(
            sanitizeText(label),
            style: AppTextStyles.meta.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _HeaderLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool highlight;

  const _HeaderLine({
    required this.icon,
    required this.text,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: highlight ? AppColors.accent : AppColors.textMuted,
        ),
        const SizedBox(width: AppSpacing.sm - 2),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: highlight ? AppColors.accent : AppColors.textSecondary,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm + 2, vertical: AppSpacing.sm - 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: AppRadius.pillBR,
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        sanitizeText(label),
        style: AppTextStyles.meta.copyWith(color: color),
      ),
    );
  }
}
