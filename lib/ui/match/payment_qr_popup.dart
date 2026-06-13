import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/ui_utils.dart';

class PaymentQrPopup extends StatefulWidget {
  final String matchId;
  final String courtName;
  final String hostId;
  final double amount;
  final String playerName;
  final int slotNumber;
  final Future<bool> Function()? onSubmitted;

  const PaymentQrPopup({
    super.key,
    required this.matchId,
    required this.courtName,
    required this.hostId,
    required this.amount,
    required this.playerName,
    required this.slotNumber,
    this.onSubmitted,
  });

  @override
  State<PaymentQrPopup> createState() => _PaymentQrPopupState();
}

class _PaymentQrPopupState extends State<PaymentQrPopup> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _hasOwnerWallet = false;
  Map<String, dynamic>? _walletData;

  @override
  void initState() {
    super.initState();
    _fetchBankInfo();
  }

  Future<void> _fetchBankInfo() async {
    try {
      final data = await _supabase
          .from('owner_wallets')
          .select()
          .eq('user_id', widget.hostId)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _walletData = data;
        _hasOwnerWallet = data != null;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasOwnerWallet = false;
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const AlertDialog(
        content: SizedBox(
          height: 100,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text(
        'Thanh toán giữ chỗ',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ModernTheme.mossGreen.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.person, color: ModernTheme.mossGreen),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(sanitizeText(widget.playerName),
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        'Đã giữ: Vị trí ${widget.slotNumber} - ${sanitizeText(widget.courtName)}',
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_hasOwnerWallet && _walletData != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                children: [
                  _BankRow(label: 'Ngân hàng', value: _walletData!['bank_name'] ?? 'Chưa cập nhật'),
                  const Divider(height: 16, color: Colors.white10),
                  _BankRow(label: 'Số tài khoản', value: _walletData!['account_number'] ?? 'Chưa cập nhật', isBold: true),
                  const Divider(height: 16, color: Colors.white10),
                  _BankRow(label: 'Chủ tài khoản', value: _walletData!['account_holder'] ?? 'Chưa cập nhật'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_walletData!['qr_url'] != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  _walletData!['qr_url'],
                  height: 200,
                  width: 200,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _QrPlaceholder(),
                ),
              )
            else
              _QrPlaceholder(),
          ] else ...[
            const SizedBox(height: 20),
            const Icon(Icons.warning_amber_rounded, size: 48, color: Colors.orangeAccent),
            const SizedBox(height: 12),
            const Text(
              'Chủ sân chưa cập nhật thông tin thanh toán.\nVui lòng liên hệ trực tiếp.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Vui lòng chuyển khoản đúng số tiền và nội dung bên dưới. Sau khi hoàn tất, nhấn "Đã chuyển khoản".',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: ModernTheme.brand.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Nội dung: ${widget.playerName} - Slot ${widget.slotNumber}',
              style: const TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.brand),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Số tiền: ${formatCurrency(widget.amount)}',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: ModernTheme.accentGreen,
            ),
          ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Đóng'),
        ),
        ElevatedButton(
          onPressed: _isSubmitting || widget.onSubmitted == null
              ? null
              : () async {
                  setState(() => _isSubmitting = true);
                  final ok = await widget.onSubmitted!();
                  if (!mounted) return;
                  setState(() => _isSubmitting = false);
                  if (ok) {
                    Navigator.pop(context, true);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Không thể ghi nhận thanh toán lúc này.'),
                      ),
                    );
                  }
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: ModernTheme.accentGreen,
          ),
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text(
                  'Đã chuyển khoản',
                  style: TextStyle(color: Colors.white),
                ),
        ),
      ],
    );
  }
}

class _BankRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;

  const _BankRow({required this.label, required this.value, this.isBold = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 13)),
        Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

class _QrPlaceholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 200,
      width: 200,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.qr_code_2, size: 64, color: Colors.white24),
          SizedBox(height: 8),
          Text('QR Code', style: TextStyle(color: Colors.white24)),
        ],
      ),
    );
  }
}
