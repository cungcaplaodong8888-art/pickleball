import 'package:flutter/material.dart';

mixin ProviderListenerMixin<T extends ChangeNotifier> {
  BuildContext get context;
  bool get mounted;

  void setupProviderListener(T provider) {
    provider.addListener(() {
      if (!mounted) return;
      final dynamic p = provider;

      // 1. Xử lý hiển thị Lỗi
      try {
        final String? errMsg = p.errorMessage as String?;
        if (errMsg != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errMsg),
              backgroundColor: Colors.red.shade700,
              behavior: SnackBarBehavior.floating,
            ),
          );
          p.clearError();
        }
      } catch (_) {}

      // 2. Xử lý hiển thị Thành công
      try {
        final String? successMsg = p.successMessage as String?;
        if (successMsg != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(successMsg),
              backgroundColor: Colors.green.shade700,
              behavior: SnackBarBehavior.floating,
            ),
          );
          p.clearSuccess();
        }
      } catch (_) {}
    });
  }

  /// Bọc Loading Overlay quanh body của Scaffold
  Widget buildWithLoading({required Widget child, required bool isLoading}) {
    return Stack(
      children: [
        child,
        if (isLoading)
          Container(
            color: Colors.black26,
            child: const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
      ],
    );
  }
}
