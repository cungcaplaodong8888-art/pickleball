import 'package:flutter/material.dart';
import '../home/player_home_screen.dart';

/// Authenticated area — user is GUARANTEED to exist at this point.
class AppShell extends StatelessWidget {
  const AppShell({super.key});

  @override
  Widget build(BuildContext context) {
    return const PlayerHomeScreen();
  }
}
