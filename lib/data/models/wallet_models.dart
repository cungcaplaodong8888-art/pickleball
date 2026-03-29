import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class Wallet {
  final String id;
  final String userId;
  final double balance;
  final DateTime createdAt;

  Wallet({
    required this.id,
    required this.userId,
    required this.balance,
    required this.createdAt,
  });

  factory Wallet.fromJson(Map<String, dynamic> json) => Wallet(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        balance: (json['balance'] as num?)?.toDouble() ?? 0.0,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  String get formattedBalance {
    final formatter = NumberFormat('#,###', 'vi_VN');
    return '${formatter.format(balance)} VNĐ';
  }
}

class Transaction {
  final String id;
  final String userId;
  final double amount;
  final String type;
  final String status;
  final String description;
  final String? reference;
  final DateTime createdAt;
  final String? confirmedBy;

  Transaction({
    required this.id,
    required this.userId,
    required this.amount,
    required this.type,
    required this.status,
    required this.description,
    this.reference,
    required this.createdAt,
    this.confirmedBy,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) => Transaction(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        amount: (json['amount'] as num).toDouble(),
        type: json['type'] as String,
        status: json['status'] as String,
        description: json['description'] as String,
        reference: json['reference'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        confirmedBy: json['confirmed_by'] as String?,
      );

  Color get statusColor {
    switch (status) {
      case 'success':
        return const Color(0xFF10B981);
      case 'pending':
        return const Color(0xFFF59E0B);
      case 'failed':
        return const Color(0xFFEF4444);
      default:
        return Colors.grey;
    }
  }

  String get statusText {
    switch (status) {
      case 'success':
        return 'Thành công';
      case 'pending':
        return 'Chờ duyệt';
      case 'failed':
        return 'Thất bại';
      default:
        return status;
    }
  }

  String get formattedAmount {
    final formatter = NumberFormat('#,###', 'vi_VN');
    return '${formatter.format(amount)} VNĐ';
  }
}
