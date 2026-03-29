import 'package:flutter/material.dart';
import '../../core/services/app_sound_service.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/wallet_provider.dart';
import '../../data/models/wallet_models.dart';

class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _showDepositDialog() {
    showDialog(
      context: context,
      builder: (context) => DepositDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watch<AuthProvider>().user!.id;
    final walletProvider = context.read<WalletProvider>();

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Ví của tôi',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: ModernTheme.textPremiumDark,
      ),
      body: FutureBuilder(
        future: walletProvider.loadWallet(userId),
        builder: (context, snapshot) {
          if (walletProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final wallet = walletProvider.wallet;
          if (wallet == null) {
            return const Center(child: Text('Không tìm thấy ví'));
          }

          return RefreshIndicator(
            onRefresh: () => walletProvider.loadWallet(userId),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                // Balance Card
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [ModernTheme.accentGreen, ModernTheme.brand],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      Text('Số dư khả dụng',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 14)),
                      const SizedBox(height: 8),
                      Text(wallet.formattedBalance,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1)),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Quick Actions
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _showDepositDialog,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.add, color: Colors.white),
                        label: const Text('Nạp tiền',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {}, // Payment later
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.payment),
                        label: const Text('Thanh toán sân'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                // Transactions
                const Text('Lịch sử giao dịch',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                ...walletProvider.transactions
                    .take(5)
                    .map((tx) => TransactionTile(tx)),
                if (walletProvider.transactions.length > 5)
                  ListTile(
                    leading: const Icon(Icons.history),
                    title: const Text('Xem tất cả'),
                    trailing: const Icon(Icons.arrow_forward_ios),
                    onTap: () {},
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class DepositDialog extends StatefulWidget {
  const DepositDialog({super.key});

  @override
  State<DepositDialog> createState() => _DepositDialogState();
}

class _DepositDialogState extends State<DepositDialog> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController =
      TextEditingController(text: 'Nạp ví Pickleball');

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _requestDeposit() async {
    final amount =
        double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;
    if (amount < 10000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Số tiền tối thiểu 10,000 VNĐ')),
      );
      return;
    }

    final userId = context.read<AuthProvider>().user!.id;
    final walletProvider = context.read<WalletProvider>();

    try {
      await walletProvider.requestDeposit(userId, amount, _noteController.text);
      if (mounted) {
        AppSoundService.play(AppSound.walletDeposit);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Yêu cầu nạp ${amount.toStringAsFixed(0)} VNĐ đã được gửi'),
            backgroundColor: ModernTheme.accentGreen,
          ),
        );
      }
    } catch (e) {
      AppSoundService.play(AppSound.walletError);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nạp tiền vào ví'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Số tiền (VNĐ)',
              prefixIcon: Icon(Icons.account_balance_wallet),
              suffixText: 'VNĐ',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            decoration: const InputDecoration(
              labelText: 'Nội dung chuyển khoản',
              prefixIcon: Icon(Icons.note),
              hintText: 'Nạp ví Pickleball Pro - [SĐT]',
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const Text('Chuyển khoản đến:',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('VPBank 0909580890 (Tô Mạnh Thắng)'),
          const SizedBox(height: 8),
          const Text('Nội dung: Tự động điền từ app'),
          const SizedBox(height: 16),
          Image.network(
            'https://api.vietqr.io/image?accountno=0909580890&bankCode=VPB&amount=100000&addInfo=NAP Pickleball',
            height: 150,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return const CircularProgressIndicator();
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: _requestDeposit,
          style: ElevatedButton.styleFrom(
              backgroundColor: ModernTheme.accentGreen),
          child:
              const Text('Gửi yêu cầu', style: TextStyle(color: Colors.white)),
        ),
      ],
    );
  }
}

class TransactionTile extends StatelessWidget {
  final Transaction transaction;

  const TransactionTile(this.transaction, {super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: transaction.statusColor.withValues(alpha: 0.2),
          foregroundColor: transaction.statusColor,
          child: Icon(transaction.status == 'success'
              ? Icons.check_circle
              : Icons.hourglass_empty),
        ),
        title: Text(transaction.description,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
            '${transaction.type.toUpperCase()} • ${transaction.statusText}'),
        trailing: Text(transaction.formattedAmount,
            style: TextStyle(
                fontWeight: FontWeight.bold, color: transaction.statusColor)),
      ),
    );
  }
}
