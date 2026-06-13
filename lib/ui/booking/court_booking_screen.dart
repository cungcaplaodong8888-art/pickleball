import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';
import '../../data/models/court_model.dart';
import '../../logic/auth_provider.dart';
import '../../logic/booking_provider.dart';

class CourtBookingScreen extends StatefulWidget {
  final Court court;

  const CourtBookingScreen({super.key, required this.court});

  @override
  State<CourtBookingScreen> createState() => _CourtBookingScreenState();
}

class _CourtBookingScreenState extends State<CourtBookingScreen> {
  DateTime _selectedDate = DateTime.now();
  String? _selectedSlot;
  List<String> _blockedStartSlots = [];
  bool _loadingSlots = false;
  int _durationMinutes = 60;

  List<String> get _allSlots {
    final slots = <String>[];
    for (int hour = 6; hour < 22; hour++) {
      slots.add('${hour.toString().padLeft(2, '0')}:00');
    }
    return slots;
  }

  String _formatPrice(double price) {
    if (price >= 1000000) return '${(price / 1000000).toStringAsFixed(1)}M';
    if (price >= 1000) return '${(price / 1000).toStringAsFixed(0)}K';
    return price.toStringAsFixed(0);
  }

  int get _durationHours => _durationMinutes ~/ 60;

  DateTime? get _selectedStartDateTime {
    if (_selectedSlot == null) return null;
    final parts = _selectedSlot!.split(':');
    final hour = int.parse(parts[0]);
    final minute = parts.length > 1 ? int.parse(parts[1]) : 0;
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      hour,
      minute,
    );
  }

  DateTime? get _selectedEndDateTime =>
      _selectedStartDateTime?.add(Duration(minutes: _durationMinutes));

  List<String> get _selectedBlockSlots {
    if (_selectedSlot == null) return const [];
    final startIndex = _allSlots.indexOf(_selectedSlot!);
    if (startIndex < 0) return const [];
    final block = <String>[];
    for (int offset = 0; offset < _durationHours; offset++) {
      final index = startIndex + offset;
      if (index >= _allSlots.length) break;
      block.add(_allSlots[index]);
    }
    return block;
  }

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  Future<void> _loadSlots() async {
    final bookingProvider = context.read<BookingProvider>();
    setState(() => _loadingSlots = true);
    _blockedStartSlots = await bookingProvider.getBookedSlots(
      widget.court.id,
      _selectedDate,
      durationMinutes: _durationMinutes,
    );
    if (!mounted) return;
    if (_selectedSlot != null && _blockedStartSlots.contains(_selectedSlot)) {
      _selectedSlot = null;
    }
    setState(() => _loadingSlots = false);
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (date == null) return;
    setState(() {
      _selectedDate = date;
      _selectedSlot = null;
    });
    await _loadSlots();
  }

  bool _isStartSlotBlocked(String slot) => _blockedStartSlots.contains(slot);

  bool _isSlotInsideSelectedBlock(String slot) =>
      _selectedBlockSlots.contains(slot);

  bool _isSelectedStartSlot(String slot) => _selectedSlot == slot;

  bool _isSlotBlockedBecauseInsideInvalidTail(String slot) {
    final index = _allSlots.indexOf(slot);
    if (index < 0) return false;
    return index + _durationHours > _allSlots.length;
  }

  bool _canTapSlot(String slot) {
    return !_isStartSlotBlocked(slot) &&
        !_isSlotBlockedBecauseInsideInvalidTail(slot) &&
        !_loadingSlots;
  }

  void _selectSlot(String slot) {
    if (!_canTapSlot(slot)) return;
    setState(() => _selectedSlot = slot);
  }

  Future<void> _book() async {
    final selectedStart = _selectedStartDateTime;
    final selectedEnd = _selectedEndDateTime;
    if (selectedStart == null || selectedEnd == null) return;

    final userId = context.read<AuthProvider>().user?.id;
    final bookingProvider = context.read<BookingProvider>();
    if (userId == null) return;

    final hourlyPrice = ((widget.court.pricePerHour ?? 0) > 0
            ? widget.court.pricePerHour!
            : 50000)
        .toDouble();
    final totalPrice = hourlyPrice * (_durationHours);

    final ok = await bookingProvider.createBooking(
      courtId: widget.court.id,
      userId: userId,
      bookingDate: _selectedDate,
      startTime:
          '${selectedStart.hour.toString().padLeft(2, '0')}:${selectedStart.minute.toString().padLeft(2, '0')}',
      endTime:
          '${selectedEnd.hour.toString().padLeft(2, '0')}:${selectedEnd.minute.toString().padLeft(2, '0')}',
      durationMinutes: _durationMinutes,
      totalPrice: totalPrice,
    );

    if (!mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    if (ok) {
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Äáº·t sÃ¢n ${sanitizeText(widget.court.name)} lÃºc ${_selectedSlot!} thÃ nh cÃ´ng.',
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: ModernTheme.accentGreen,
        ),
      );
      return;
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(bookingProvider.errorMessage ?? 'Lá»—i Ä‘áº·t sÃ¢n'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final booking = context.watch<BookingProvider>();
    final hourlyPrice = ((widget.court.pricePerHour ?? 0) > 0
            ? widget.court.pricePerHour!
            : 50000)
        .toDouble();
    final totalPrice = hourlyPrice * _durationHours;
    final selectedEnd = _selectedEndDateTime;
    final selectedStart = _selectedStartDateTime;

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: Text(
          sanitizeText(widget.court.name),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: ModernTheme.cardShadow,
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.sports_tennis,
                    color: ModernTheme.accentGreen,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sanitizeText(widget.court.name),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        sanitizeText(sanitizeText(widget.court.address)),
                        style:
                            const TextStyle(color: Colors.grey, fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${_formatPrice(hourlyPrice)}/giá»',
                        style: const TextStyle(
                          color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DropdownButtonFormField<int>(
              value: _durationMinutes,
              decoration: InputDecoration(
                labelText: 'Thá»i lÆ°á»£ng',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                prefixIcon: const Icon(Icons.timelapse_outlined),
              ),
              items: const [
                DropdownMenuItem(value: 60, child: Text('1 giá»')),
                DropdownMenuItem(value: 120, child: Text('2 giá»')),
                DropdownMenuItem(value: 180, child: Text('3 giá»')),
              ],
              onChanged: (value) async {
                if (value == null) return;
                setState(() {
                  _durationMinutes = value;
                  _selectedSlot = null;
                });
                await _loadSlots();
              },
            ),
          ),
          const SizedBox(height: 12),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.schedule_outlined,
                  color: ModernTheme.brand,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _selectedSlot == null
                        ? 'Chá»n giá» báº¯t Ä‘áº§u. Há»‡ thá»‘ng sáº½ khÃ³a cáº£ khung $_durationHours giá» liÃªn tiáº¿p.'
                        : 'Äang chá»n khung $_durationHours giá» tá»« $_selectedSlot Ä‘áº¿n ${_formatTime(selectedEnd)}.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: ModernTheme.accentGreen.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      color: ModernTheme.accentGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${_selectedDate.day}/${_selectedDate.month}/${_selectedDate.year}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.chevron_right, color: Colors.grey),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Text(
                  'Chá»n giá» báº¯t Ä‘áº§u',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: ModernTheme.textPremiumDark,
                  ),
                ),
                const Spacer(),
                _LegendDot(
                    color: Colors.white,
                    borderColor: Colors.grey.shade300,
                    label: 'Trá»‘ng'),
                const SizedBox(width: 8),
                _LegendDot(
                    color: Colors.grey.shade200,
                    borderColor: Colors.grey.shade300,
                    label: 'Bá»‹ khÃ³a'),
                const SizedBox(width: 8),
                _LegendDot(
                    color: ModernTheme.brand.withValues(alpha: 0.18),
                    borderColor: ModernTheme.brand,
                    label: 'Khung chá»n'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loadingSlots
                ? const Center(child: CircularProgressIndicator())
                : GridView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      childAspectRatio: 1.85,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: _allSlots.length,
                    itemBuilder: (_, index) {
                      final slot = _allSlots[index];
                      final blockedStart = _isStartSlotBlocked(slot);
                      final inSelectedBlock = _isSlotInsideSelectedBlock(slot);
                      final selectedStartSlot = _isSelectedStartSlot(slot);
                      final invalidTail =
                          _isSlotBlockedBecauseInsideInvalidTail(slot);
                      final tappable = _canTapSlot(slot);

                      final backgroundColor = blockedStart || invalidTail
                          ? Colors.grey.shade200
                          : selectedStartSlot
                              ? ModernTheme.accentGreen
                              : inSelectedBlock
                                  ? ModernTheme.brand.withValues(alpha: 0.18)
                                  : Colors.white;
                      final borderColor = blockedStart || invalidTail
                          ? Colors.grey.shade300
                          : selectedStartSlot
                              ? ModernTheme.accentGreen
                              : inSelectedBlock
                                  ? ModernTheme.brand
                                  : Colors.grey.shade300;
                      final textColor = blockedStart || invalidTail
                          ? Colors.grey
                          : selectedStartSlot
                              ? Colors.white
                              : ModernTheme.textPremiumDark;

                      return GestureDetector(
                        onTap: tappable ? () => _selectSlot(slot) : null,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: backgroundColor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: borderColor,
                                width: selectedStartSlot ? 2 : 1),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                slot,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                blockedStart || invalidTail
                                    ? 'KhÃ³a'
                                    : selectedStartSlot
                                        ? 'Báº¯t Ä‘áº§u'
                                        : inSelectedBlock
                                            ? 'Trong block'
                                            : 'Trá»‘ng',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: selectedStartSlot
                                      ? Colors.white.withValues(alpha: 0.92)
                                      : textColor.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: ModernTheme.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'TÃ³m táº¯t Ä‘áº·t sÃ¢n',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 10),
                _SummaryRow(
                  label: 'Giá» báº¯t Ä‘áº§u',
                  value: selectedStart == null
                      ? '--:--'
                      : _formatTime(selectedStart),
                ),
                _SummaryRow(
                  label: 'Thá»i lÆ°á»£ng',
                  value: '$_durationHours giá»',
                ),
                _SummaryRow(
                  label: 'Giá» káº¿t thÃºc',
                  value:
                      selectedEnd == null ? '--:--' : _formatTime(selectedEnd),
                ),
                _SummaryRow(
                  label: 'Tá»•ng tiá»n',
                  value: formatCurrency(totalPrice),
                  emphasize: true,
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: (_selectedSlot == null || booking.isLoading)
                      ? null
                      : _book,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    backgroundColor: ModernTheme.accentGreen,
                  ),
                  child: booking.isLoading
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _selectedSlot == null
                              ? 'Chá»n giá» Ä‘á»ƒ Ä‘áº·t sÃ¢n'
                              : 'XÃ¡c nháº­n khung $_durationHours giá»',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime? value) {
    if (value == null) return '--:--';
    return '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final Color borderColor;
  final String label;

  const _LegendDot({
    required this.color,
    required this.borderColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: borderColor),
          ),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasize;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  @override
  Widget build(BuildContext context) {
    final valueStyle = TextStyle(
      fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
      color: emphasize ? ModernTheme.accentGreen : ModernTheme.textPremiumDark,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          Text(value, style: valueStyle),
        ],
      ),
    );
  }
}
