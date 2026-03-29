import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../data/models/wallet_models.dart';

class WalletProvider extends ChangeNotifier {
  final _supabase = Supabase.instance.client;

  Wallet? _wallet;
  List<Transaction> _transactions = [];
  bool _isLoading = false;
  String? _error;

  Wallet? get wallet => _wallet;
  List<Transaction> get transactions => _transactions;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<void> loadWallet(String userId) async {
    _isLoading = true;
    _error = null;
    // Notify after frame to avoid build-time notify
    WidgetsBinding.instance.addPostFrameCallback((_) {
      notifyListeners();
    });

    try {
      // Get wallet (auto-create if missing via DB trigger)
      final walletData = await _supabase
          .from('wallets')
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (walletData == null) {
        // Create wallet
        await _supabase.from('wallets').insert({
          'user_id': userId,
          'balance': 0,
        });
        await Future.delayed(const Duration(milliseconds: 500));
        final newWalletData = await _supabase
            .from('wallets')
            .select()
            .eq('user_id', userId)
            .single();
        _wallet = Wallet.fromJson(newWalletData);
      } else {
        _wallet = Wallet.fromJson(walletData);
      }

      // Recent transactions
      final txData = await _supabase
          .from('transactions')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(20);

      _transactions = txData.map((json) => Transaction.fromJson(json)).toList();
      debugPrint('[Wallet] Loaded balance: ${_wallet!.formattedBalance}');
    } catch (e) {
      _error = 'Không thể tải ví: $e';
      debugPrint('[Wallet] Load error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String> requestDeposit(
      String userId, double amount, String description) async {
    try {
      final reference = 'NAP${DateTime.now().millisecondsSinceEpoch}';

      final result = await _supabase
          .from('transactions')
          .insert({
            'user_id': userId,
            'amount': amount, // Save raw VNĐ
            'type': 'deposit',
            'status': 'pending',
            'description': description,
            'reference': reference,
          })
          .select('id')
          .single();

      final txId = result['id'] as String;
      await loadWallet(userId);
      debugPrint(
          '[Wallet] Deposit request: $txId - ${amount.toStringAsFixed(0)} VNĐ');
      return txId;
    } catch (e) {
      debugPrint('[Wallet] Request deposit error: $e');
      throw Exception('Tạo yêu cầu nạp thất bại');
    }
  }

  Future<void> confirmTransaction(String txId, String adminId) async {
    try {
      // Update transaction status
      await _supabase.from('transactions').update({
        'status': 'success',
        'confirmed_by': adminId,
      }).eq('id', txId);

      // Update wallet (use SQL expression)
      await _supabase.rpc('add_wallet_balance', params: {
        'tx_id': txId,
      });

      debugPrint('[Wallet] Confirmed TX $txId');
    } catch (e) {
      debugPrint('[Wallet] Confirm error: $e');
      rethrow;
    }
  }

  Future<void> rejectTransaction(String txId, String reason) async {
    try {
      await _supabase.from('transactions').update({
        'status': 'failed',
        'description': reason,
      }).eq('id', txId);
    } catch (e) {
      rethrow;
    }
  }

  Future<List<Transaction>> getPendingDeposits({String? ownerId}) async {
    try {
      final query = _supabase.from('transactions').select(
          '*, profiles!transactions_user_id_fkey(display_name, email, phone)');

      if (ownerId != null) {
        query.eq('owner_id', ownerId); // Owner filter
      } else {
        query.eq('status', 'pending').eq('type', 'deposit');
      }

      final data = await query.order('created_at', ascending: false);
      return data.map((json) => Transaction.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }
}
