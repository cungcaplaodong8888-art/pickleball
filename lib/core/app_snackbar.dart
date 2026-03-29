import 'package:flutter/material.dart';
import 'theme/modern_theme.dart';

/// Global snackbar utility - call from anywhere with context
class AppSnackbar {
  static void success(BuildContext context, String message) {
    _show(context, message, ModernTheme.accentGreen, Icons.check_circle_outline);
  }

  static void error(BuildContext context, String message) {
    _show(context, message, Colors.red, Icons.error_outline);
  }

  static void info(BuildContext context, String message) {
    _show(context, message, Colors.blue, Icons.info_outline);
  }

  static void warning(BuildContext context, String message) {
    _show(context, message, Colors.orange, Icons.warning_amber_outlined);
  }

  static void _show(BuildContext context, String message, Color color, IconData icon) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Row(children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(message,
                style: const TextStyle(color: Colors.white, fontSize: 13))),
          ]),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          duration: const Duration(seconds: 3),
        ),
      );
  }
}
