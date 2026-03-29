import 'package:flutter/material.dart';

class PresenceHelper {
  static bool isUserOnline(DateTime? lastActive) {
    if (lastActive == null) return false;
    final diff = DateTime.now().difference(lastActive);
    return diff.inMinutes < 5;
  }

  static String getStatusText(DateTime? lastActive) {
    if (lastActive == null) return 'Ngoại tuyến';
    if (isUserOnline(lastActive)) return 'Đang hoạt động';
    
    final diff = DateTime.now().difference(lastActive);
    if (diff.inMinutes < 60) {
      return 'Hoạt động ${diff.inMinutes} phút trước';
    } else if (diff.inHours < 24) {
      return 'Hoạt động ${diff.inHours} giờ trước';
    } else {
      return 'Hoạt động ${diff.inDays} ngày trước';
    }
  }

  static Color getStatusColor(DateTime? lastActive) {
    return isUserOnline(lastActive) ? Colors.green : Colors.grey;
  }
}
