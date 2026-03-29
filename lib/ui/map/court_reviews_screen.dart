import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/theme/modern_theme.dart';

/// Court reviews stored via feed_posts with metadata tag.
/// Uses feed_posts with content prefix "[REVIEW:court_id]" convention
/// to avoid needing a new table not in schema.
class CourtReviewsScreen extends StatefulWidget {
  final String courtId;
  final String courtName;
  const CourtReviewsScreen({super.key, required this.courtId, required this.courtName});
  @override
  State<CourtReviewsScreen> createState() => _CourtReviewsScreenState();
}

class _CourtReviewsScreenState extends State<CourtReviewsScreen> {
  final _supabase = Supabase.instance.client;
  List<_Review> _reviews = [];
  bool _loading = true;
  bool _submitting = false;
  int _myRating = 0;
  final _ctrl = TextEditingController();
  String? _myId;
  String? _myName;
  double get _avgRating {
    if (_reviews.isEmpty) return 0;
    return _reviews.fold<double>(0, (s, r) => s + r.rating) / _reviews.length;
  }

  @override
  void initState() {
    super.initState();
    _myId = _supabase.auth.currentUser?.id;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final prefix = '[REVIEW:${widget.courtId}]';
      final data = await _supabase
          .from('feed_posts')
          .select('*, profiles(display_name, avatar_url)')
          .like('content', '$prefix%')
          .order('created_at', ascending: false);

      final me = _myId != null
          ? await _supabase.from('profiles').select('display_name').eq('id', _myId!).maybeSingle()
          : null;
      _myName = me?['display_name'] as String?;

      if (mounted) {
        setState(() {
          _reviews = (data as List).map((j) => _Review.fromJson(j, prefix)).toList();
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('Reviews load: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_myRating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select a rating.')));
      return;
    }
    if (_myId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sign in to leave a review.')));
      return;
    }
    setState(() => _submitting = true);
    try {
      final prefix = '[REVIEW:${widget.courtId}]';
      final content = '$prefix[RATING:$_myRating] ${_ctrl.text.trim()}';
      await _supabase.from('feed_posts').insert({
        'user_id': _myId,
        'content': content,
      });
      if (!mounted) return;
      _ctrl.clear();
      setState(() { _myRating = 0; });
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Review submitted! ⭐')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: Text('${widget.courtName} — Reviews',
            style: const TextStyle(fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: Column(children: [
        // Average rating banner
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Text(_avgRating.toStringAsFixed(1),
                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold,
                    color: ModernTheme.textPremiumDark)),
            const SizedBox(width: 12),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: List.generate(5, (i) => Icon(
                i < _avgRating.round() ? Icons.star : Icons.star_border,
                color: const Color(0xFFFFD700), size: 20))),
              Text('${_reviews.length} review${_reviews.length != 1 ? "s" : ""}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12)),
            ]),
          ]),
        ),
        const Divider(height: 1),

        // Review list
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _reviews.isEmpty
                  ? const Center(child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.star_border, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('No reviews yet. Be the first!',
                            style: TextStyle(color: Colors.grey)),
                      ]))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _reviews.length,
                        itemBuilder: (_, i) => _ReviewCard(review: _reviews[i]),
                      ),
                    ),
        ),

        // Write review
        if (_myId != null)
          _WriteReview(
            myRating: _myRating,
            ctrl: _ctrl,
            submitting: _submitting,
            onRatingChanged: (r) => setState(() => _myRating = r),
            onSubmit: _submit,
          ),
      ]),
    );
  }
}

class _Review {
  final String id, authorName, text;
  final String? photoUrl;
  final int rating;
  final DateTime createdAt;

  _Review({required this.id, required this.authorName, required this.text,
      this.photoUrl, required this.rating, required this.createdAt});

  static _Review fromJson(Map<String, dynamic> j, String prefix) {
    final profile = j['profiles'] as Map<String, dynamic>?;
    final rawContent = j['content'] as String? ?? '';
    // Parse content: "[REVIEW:id][RATING:n] text"
    final ratingMatch = RegExp(r'\[RATING:(\d)\]').firstMatch(rawContent);
    final rating = ratingMatch != null ? int.parse(ratingMatch.group(1)!) : 3;
    final text = rawContent
        .replaceAll(RegExp(r'\[REVIEW:[^\]]+\]'), '')
        .replaceAll(RegExp(r'\[RATING:\d\]'), '')
        .trim();
    return _Review(
      id: j['id']?.toString() ?? '',
      authorName: profile?['display_name'] as String? ?? 'Player',
      photoUrl: profile?['avatar_url'] as String?,
      text: text,
      rating: rating.clamp(1, 5),
      createdAt: DateTime.tryParse(j['created_at'] ?? '') ?? DateTime.now(),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  final _Review review;
  const _ReviewCard({required this.review});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 18,
                backgroundImage: review.photoUrl != null
                    ? NetworkImage(review.photoUrl!) : null,
                backgroundColor: ModernTheme.accentGreen.withValues(alpha: 0.15),
                child: review.photoUrl == null
                    ? Text(review.authorName[0].toUpperCase(),
                        style: const TextStyle(color: ModernTheme.accentGreen,
                            fontWeight: FontWeight.bold))
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(review.authorName,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                Text(DateFormat('d MMM yyyy').format(review.createdAt),
                    style: const TextStyle(color: Colors.grey, fontSize: 11)),
              ])),
              Row(children: List.generate(5, (i) => Icon(
                i < review.rating ? Icons.star : Icons.star_border,
                color: const Color(0xFFFFD700), size: 16))),
            ]),
            if (review.text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(review.text, style: const TextStyle(fontSize: 14, height: 1.4)),
            ],
          ]),
        ),
      );
}

class _WriteReview extends StatelessWidget {
  final int myRating;
  final TextEditingController ctrl;
  final bool submitting;
  final ValueChanged<int> onRatingChanged;
  final VoidCallback onSubmit;
  const _WriteReview({required this.myRating, required this.ctrl,
      required this.submitting, required this.onRatingChanged, required this.onSubmit});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8)],
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16,
            MediaQuery.of(context).viewInsets.bottom + 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Write a Review',
              style: TextStyle(fontWeight: FontWeight.bold,
                  color: ModernTheme.textPremiumDark)),
          const SizedBox(height: 10),
          // Star selector
          Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (i) => GestureDetector(
            onTap: () => onRatingChanged(i + 1),
            child: Icon(
              i < myRating ? Icons.star : Icons.star_border,
              color: const Color(0xFFFFD700),
              size: 32,
            ),
          ))),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: ctrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Share your experience…',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none),
                  filled: true, fillColor: Colors.grey.shade100,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: submitting ? null : onSubmit,
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
              child: submitting
                  ? const SizedBox(width: 18, height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Post'),
            ),
          ]),
        ]),
      );
}
