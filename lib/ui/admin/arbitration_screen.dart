import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/auth_provider.dart';
import '../../logic/match_provider.dart';

class ArbitrationScreen extends StatefulWidget {
  const ArbitrationScreen({super.key});

  @override
  State<ArbitrationScreen> createState() => _ArbitrationScreenState();
}

class _ArbitrationScreenState extends State<ArbitrationScreen> {
  late final Stream<List<Map<String, dynamic>>> _disputesStream;

  @override
  void initState() {
    super.initState();
    _disputesStream = Supabase.instance.client
        .from('matches')
        .stream(primaryKey: ['id'])
        .eq('status', 'disputed')
        .order('created_at');
  }

  @override
  Widget build(BuildContext context) {
    final uid = context.read<AuthProvider>().user?.id;

    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Tranh chấp & Trọng tài', 
            style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        elevation: 0,
        centerTitle: true,
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _disputesStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Lỗi: ${snapshot.error}'));
          }

          final rawMatches = snapshot.data ?? [];
          
          return FutureBuilder<List<Map<String, dynamic>>>(
            future: _filterByOwnership(rawMatches, uid),
            builder: (context, filteredSnapshot) {
              if (filteredSnapshot.connectionState == ConnectionState.waiting && rawMatches.isNotEmpty) {
                return const Center(child: CircularProgressIndicator());
              }
              
              final matches = filteredSnapshot.data ?? [];
              if (matches.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.gavel_rounded, size: 64, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      const Text('Không có tranh chấp cần xử lý', 
                          style: TextStyle(color: Colors.grey, fontSize: 16)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: matches.length,
                itemBuilder: (context, index) {
                  return _DisputeCard(matchData: matches[index]);
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<List<Map<String, dynamic>>> _filterByOwnership(List<Map<String, dynamic>> matches, String? uid) async {
    if (uid == null || matches.isEmpty) return [];
    
    final courtIds = matches.map((m) => m['court_id'] as String).toSet().toList();
    final courtRes = await Supabase.instance.client
        .from('courts')
        .select('id, name, owner_id')
        .inFilter('id', courtIds);
    
    final ownedCourtIds = (courtRes as List)
        .where((c) => c['owner_id'] == uid)
        .map((c) => c['id'] as String)
        .toSet();
    
    final courtNames = { for (var c in courtRes) c['id'] as String: c['name'] as String };
    
    return matches.where((m) => ownedCourtIds.contains(m['court_id'])).map((m) {
      final copy = Map<String, dynamic>.from(m);
      copy['court_name'] = courtNames[m['court_id']];
      return copy;
    }).toList();
  }
}

class _DisputeCard extends StatelessWidget {
  final Map<String, dynamic> matchData;
  const _DisputeCard({required this.matchData});

  @override
  Widget build(BuildContext context) {
    final matchId = matchData['id'] as String;
    final courtName = matchData['court_name'] as String? ?? 'Sân không xác định';
    final reason = matchData['dispute_reason'] as String? ?? 'Không có lý do';
    final date = DateTime.tryParse(matchData['match_time'] ?? '') ?? DateTime.now();

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.red.shade100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text('TRANH CHẤP', 
                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 10)),
                ),
                const Spacer(),
                Text(DateFormat('HH:mm - dd/MM').format(date), 
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 12),
            Text(courtName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            const Divider(height: 24),
            
            FutureBuilder<Map<String, dynamic>?>(
              future: _getReportedScore(matchId),
              builder: (context, snapshot) {
                final result = snapshot.data;
                final scoreA = result?['team_a_score'] ?? '?';
                final scoreB = result?['team_b_score'] ?? '?';
                
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tỉ số Đội A mới báo:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text('$scoreA - $scoreB', 
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.blue)),
                  ],
                );
              },
            ),
            
            const SizedBox(height: 16),
            const Text('Lý do Đội B khiếu nại:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.orange.shade100),
              ),
              child: Text(reason, style: const TextStyle(fontStyle: FontStyle.italic)),
            ),
            
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _showResolveDialog(context, matchId),
                icon: const Icon(Icons.gavel, size: 18),
                label: const Text('PHÁN QUYẾT', style: TextStyle(fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: ModernTheme.accentGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>?> _getReportedScore(String matchId) async {
    try {
      final res = await Supabase.instance.client
          .from('match_results')
          .select('team_a_score, team_b_score')
          .eq('match_id', matchId)
          .maybeSingle();
      return res;
    } catch (_) {
      return null;
    }
  }

  void _showResolveDialog(BuildContext context, String matchId) {
    final scoreACtrl = TextEditingController();
    final scoreBCtrl = TextEditingController();
    
    showDialog(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Phán quyết cuối cùng'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nhập tỉ số chính xác sau khi đã xác minh:', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: scoreACtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'Team A', border: OutlineInputBorder()),
                  ),
                ),
                const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('-', style: TextStyle(fontSize: 24))),
                Expanded(
                  child: TextField(
                    controller: scoreBCtrl,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(labelText: 'Team B', border: OutlineInputBorder()),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: ModernTheme.accentGreen),
            onPressed: () async {
              final matchProvider = context.read<MatchProvider>();
              final authProvider = context.read<AuthProvider>();
              final a = int.tryParse(scoreACtrl.text);
              final b = int.tryParse(scoreBCtrl.text);
              if (a == null || b == null) return;
              
              final ok = await matchProvider.resolveDispute(
                matchId: matchId,
                resolverId: authProvider.user?.id ?? '',
                scoreA: [a],
                scoreB: [b],
                setsPlayed: 1,
              );
              
              if (context.mounted) {
                Navigator.pop(d);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? '✅ Đã ban hành phán quyết. ELO đã cập nhật.' : 'Lỗi khi xử lý.')));
              }
            },
            child: const Text('Chốt kết quả', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
