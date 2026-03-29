import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../data/models/user_model.dart';
import '../../data/models/court_model.dart';
import '../community/player_profile_screen.dart';
import '../map/court_detail_screen.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  final _ctrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  List<AppUser> _players = [];
  List<Court> _courts = [];
  List<String> _history = [];
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _loadHistory();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tab.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => _history = p.getStringList('search_history') ?? []);
  }

  Future<void> _saveToHistory(String q) async {
    if (q.trim().isEmpty) return;
    final p = await SharedPreferences.getInstance();
    final list = List<String>.from(_history);
    list.remove(q);
    list.insert(0, q);
    if (list.length > 8) list.removeLast();
    await p.setStringList('search_history', list);
    if (mounted) setState(() => _history = list);
  }

  Future<void> _clearHistory() async {
    final p = await SharedPreferences.getInstance();
    await p.remove('search_history');
    if (mounted) setState(() => _history = []);
  }

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() { _players = []; _courts = []; });
      return;
    }
    if (q.trim().length < 2) return;
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search(q.trim());
      _saveToHistory(q.trim());
    });
  }

  Future<void> _search(String q) async {
    setState(() => _searching = true);
    try {
      final results = await Future.wait([
        _supabase
            .from('profiles')
            .select('id, display_name, avatar_url, elo_rating, wins, matches_played')
            .ilike('display_name', '%$q%')
            .limit(20),
        _supabase
            .from('courts')
            .select()
            .or('name.ilike.%$q%,city.ilike.%$q%,address.ilike.%$q%')
            .limit(20),
      ]);
      if (mounted) {
        setState(() {
          _players = (results[0] as List).map((j) => AppUser.fromJson(j)).toList();
          _courts = (results[1] as List).map((j) => Court.fromJson(j)).toList();
          _searching = false;
        });
        // Switch to tab with results
        if (_players.isEmpty && _courts.isNotEmpty) _tab.animateTo(1);
        if (_courts.isEmpty && _players.isNotEmpty) _tab.animateTo(0);
      }
    } catch (e) {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _ctrl.text;
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context)!.searchPlayersCourts,
              prefixIcon: _searching
                  ? const SizedBox(width: 40, height: 40,
                      child: Center(child: SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))))
                  : const Icon(Icons.search, size: 20),
              suffixIcon: _ctrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _ctrl.clear();
                        setState(() { _players = []; _courts = []; });
                      })
                  : null,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none),
              filled: true,
              fillColor: Colors.grey.shade100,
            ),
            onChanged: (v) { setState(() {}); _onSearchChanged(v); },
          ),
        ),
        bottom: TabBar(
          controller: _tab,
          labelColor: ModernTheme.accentGreen,
          unselectedLabelColor: ModernTheme.textPremiumGray,
          indicatorColor: ModernTheme.accentGreen,
          tabs: [
            Tab(text: '${AppLocalizations.of(context)!.players}${_players.isNotEmpty ? " (${_players.length})" : ""}'),
            Tab(text: '${AppLocalizations.of(context)!.tabCourts}${_courts.isNotEmpty ? " (${_courts.length})" : ""}'),
          ],
        ),
      ),
      body: query.isEmpty
          ? _HistoryPrompt(
              history: _history,
              onSelect: (q) {
                _ctrl.text = q;
                setState(() {});
                _onSearchChanged(q);
              },
              onClear: _clearHistory,
            )
          : TabBarView(
              controller: _tab,
              children: [
                _PlayerResults(players: _players, searching: _searching),
                _CourtResults(courts: _courts, searching: _searching),
              ],
            ),
    );
  }
}

class _HistoryPrompt extends StatelessWidget {
  final List<String> history;
  final ValueChanged<String> onSelect;
  final VoidCallback onClear;
  const _HistoryPrompt({required this.history, required this.onSelect, required this.onClear});

  @override
  Widget build(BuildContext context) {
    if (history.isEmpty) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.search_rounded, size: 72, color: Colors.grey.shade300),
        const SizedBox(height: 14),
        Text(AppLocalizations.of(context)!.searchPlayersCourts,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        Text('Start typing to search',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
      ]));
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      Row(children: [
        const Icon(Icons.history, size: 16, color: Colors.grey),
        const SizedBox(width: 8),
        Text(AppLocalizations.of(context)!.recentSearches,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
        const Spacer(),
        GestureDetector(
          onTap: onClear,
          child: Text(AppLocalizations.of(context)!.clear, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ),
      ]),
      const SizedBox(height: 10),
      ...history.map((q) => ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.history, color: Colors.grey, size: 18),
        title: Text(q),
        trailing: const Icon(Icons.north_west, size: 14, color: Colors.grey),
        onTap: () => onSelect(q),
        dense: true,
      )),
    ]);
  }
}

class _EmptyPrompt extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.search, size: 72, color: Colors.grey.shade300),
          const SizedBox(height: 14),
          Text(AppLocalizations.of(context)!.searchPlayersCourts,
              style: const TextStyle(fontSize: 17, color: ModernTheme.textPremiumDark,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          const Text('Start typing to find people or venues',
              style: TextStyle(color: Colors.grey, fontSize: 13)),
        ]),
      );
}

class _PlayerResults extends StatelessWidget {
  final List<AppUser> players;
  final bool searching;
  const _PlayerResults({required this.players, required this.searching});

  @override
  Widget build(BuildContext context) {
    if (searching) return const Center(child: CircularProgressIndicator());
    if (players.isEmpty) return Center(
        child: Text(AppLocalizations.of(context)!.noPlayersFound, style: const TextStyle(color: Colors.grey)));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: players.length,
      itemBuilder: (_, i) {
        final p = players[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => PlayerProfileScreen(playerId: p.id))),
            leading: CircleAvatar(
              backgroundImage: p.photoUrl != null ? NetworkImage(p.photoUrl!) : null,
              backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
              child: p.photoUrl == null
                  ? Text(p.displayName.isNotEmpty ? p.displayName[0].toUpperCase() : '?',
                      style: const TextStyle(color: ModernTheme.accentGreen,
                          fontWeight: FontWeight.bold))
                  : null,
            ),
            title: Text(p.displayName,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Row(children: [
              _MiniChip(p.rankTitle, _rankColor(p.rankTitle)),
              const SizedBox(width: 6),
              Text('${p.eloRating} ELO',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ]),
            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text('${p.wins}W', style: const TextStyle(fontWeight: FontWeight.bold,
                  color: ModernTheme.accentGreen, fontSize: 13)),
              Text('${p.matchesPlayed}M',
                  style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ]),
          ),
        );
      },
    );
  }

  Color _rankColor(String r) {
    switch (r) {
      case 'Diamond': return Colors.cyan;
      case 'Platinum': return Colors.blueGrey;
      case 'Gold': return const Color(0xFFFFD700);
      case 'Silver': return Colors.grey;
      default: return const Color(0xFFCD7F32);
    }
  }
}

class _CourtResults extends StatelessWidget {
  final List<Court> courts;
  final bool searching;
  const _CourtResults({required this.courts, required this.searching});

  @override
  Widget build(BuildContext context) {
    if (searching) return const Center(child: CircularProgressIndicator());
    if (courts.isEmpty) return Center(
        child: Text(AppLocalizations.of(context)!.noCourtsFound, style: const TextStyle(color: Colors.grey)));
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: courts.length,
      itemBuilder: (_, i) {
        final c = courts[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => CourtDetailScreen(court: c))),
            leading: Container(
              width: 44, height: 44,
              decoration: BoxDecoration(
                color: ModernTheme.accentGreen.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.sports_tennis,
                  color: ModernTheme.accentGreen, size: 22),
            ),
            title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              [c.address, c.city].where((s) => s != null && s.isNotEmpty).join(', '),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12)),
            trailing: const Icon(Icons.chevron_right, color: Colors.grey, size: 18),
          ),
        );
      },
    );
  }
}

class _MiniChip extends StatelessWidget {
  final String label;
  final Color color;
  const _MiniChip(this.label, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(label, style: TextStyle(fontSize: 10, color: color,
            fontWeight: FontWeight.bold)),
      );
}
