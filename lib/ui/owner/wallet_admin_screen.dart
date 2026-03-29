import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/wallet_provider.dart';
import '../../data/models/wallet_models.dart';

class WalletAdminScreen extends StatefulWidget {
  const WalletAdminScreen({super.key});

  @override
  State<WalletAdminScreen> createState() => _WalletAdminScreenState();
}

class _WalletAdminScreenState extends State<WalletAdminScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Quản lý nạp tiền',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: ModernTheme.textPremiumDark,
      ),
      body: Consumer<WalletProvider>(
        builder: (context, walletProvider, child) {
          return FutureBuilder<List<Transaction>>(
            future: walletProvider.getPendingDeposits(),
            builder: (context, snapshot) {
              if (walletProvider.isLoading) {
                return const Center(child: CircularProgressIndicator());
              }

              final pendingDeposits = snapshot.data ?? [];

              if (pendingDeposits.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.account_balance_wallet_outlined,
                          size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('Không có yêu cầu nạp nào',
                          style: TextStyle(fontSize: 18, color: Colors.grey)),
                      Text('Yêu cầu sẽ xuất hiện khi người chơi nạp tiền',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                );
              }

              return RefreshIndicator(
                onRefresh: () => walletProvider.getPendingDeposits(),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: pendingDeposits.length,
                  itemBuilder: (context, index) {
                    final tx = pendingDeposits[index];
                    return PendingDepositCard(transaction: tx);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class PendingDepositCard extends StatelessWidget {
  final Transaction transaction;

  const PendingDepositCard({
    super.key,
    required this.transaction,
  });

  @override
  Widget build(BuildContext context) {
    final walletProvider = context.read<WalletProvider>();
    final adminId = context.read<AuthProvider>().user!.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.orange.withValues(alpha: 0.2),
                  child: const Icon(Icons.pending, color: Colors.orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(transaction.description,
                          style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                          'Nạp tiền • ${transaction.createdAt.toLocal().toString().substring(0, 16)}'),
                    ],
                  ),
                ),
                Text(transaction.formattedAmount,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await walletProvider.confirmTransaction(
                            transaction.id, adminId);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                                'Đã xác nhận nạp ${transaction.formattedAmount} cho ${transaction.userId}'),
                            backgroundColor: Colors.green,
                          ),
                        );
                      } catch (e) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Lỗi: $e')),
                        );
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Xác nhận nhận tiền'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final reason = await _showRejectDialog(context);
                      if (reason != null) {
                        try {
                          await walletProvider.rejectTransaction(
                              transaction.id, reason);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Đã từ chối')),
                          );
                        } catch (e) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Lỗi: $e')),
                          );
                        }
                      }
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                    ),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Từ chối'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _showRejectDialog(BuildContext context) async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Từ chối nạp tiền'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'Lý do từ chối (VD: Số tiền sai)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.trim().isNotEmpty) {
                Navigator.pop(context, controller.text.trim());
              }
            },
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );
  }
}
