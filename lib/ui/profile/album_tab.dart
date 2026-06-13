import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import '../../core/theme/modern_theme.dart';
import '../../core/utils/image_helper.dart';
import '../../core/services/social_activity_service.dart';

// ── Model ─────────────────────────────────────────────────────────
class AlbumPhoto {
  final String id;
  final String imageUrl;
  final String? caption;
  final DateTime createdAt;

  AlbumPhoto({
    required this.id,
    required this.imageUrl,
    this.caption,
    required this.createdAt,
  });

  factory AlbumPhoto.fromJson(Map<String, dynamic> j) => AlbumPhoto(
        id: j['id'] as String,
        imageUrl: j['image_url'] as String,
        caption: j['caption'] as String?,
        createdAt: DateTime.parse(j['created_at'] as String),
      );
}

// ── Album Tab Widget ──────────────────────────────────────────────
class AlbumTab extends StatefulWidget {
  final String userId;
  final String displayName;
  final bool isOwnProfile;

  const AlbumTab({
    super.key,
    required this.userId,
    required this.displayName,
    this.isOwnProfile = false,
  });

  @override
  State<AlbumTab> createState() => _AlbumTabState();
}

class _AlbumTabState extends State<AlbumTab> {
  final _supabase = Supabase.instance.client;
  List<AlbumPhoto> _photos = [];
  bool _loading = true;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
  }

  Future<void> _loadPhotos() async {
    setState(() => _loading = true);
    try {
      final data = await _supabase
          .from('user_albums')
          .select()
          .eq('user_id', widget.userId)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _photos = (data as List).map((j) => AlbumPhoto.fromJson(j)).toList();
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('[AlbumTab] $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;

    // Ask for caption
    String? caption;
    caption = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final ctrl = TextEditingController();
        return AlertDialog(
          title: const Text('Thêm chú thích (tuỳ chọn)'),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Nhập chú thích...'),
            maxLength: 150,
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Bỏ qua')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                child: const Text('Tải lên')),
          ],
        );
      },
    );

    if (!mounted) return;
    setState(() => _uploading = true);

    try {
      final compressed = await ImageHelper.resizeAlbumPhoto(picked);
      if (compressed == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Ảnh quá lớn (max 2MB sau nén)'),
              backgroundColor: Colors.red));
        }
        return;
      }

      final ts = DateTime.now().millisecondsSinceEpoch;
      final path = '${widget.userId}/album/$ts.jpg';
      await _supabase.storage.from('user-albums').uploadBinary(
            path,
            compressed,
            fileOptions:
                const FileOptions(upsert: true, contentType: 'image/jpeg'),
          );
      final imageUrl =
          _supabase.storage.from('user-albums').getPublicUrl(path);

      // Save to DB
      await _supabase.from('user_albums').insert({
        'user_id': widget.userId,
        'image_url': imageUrl,
        'caption': caption?.isEmpty == true ? null : caption,
        'created_at': DateTime.now().toIso8601String(),
      });

      // Auto-post to social feed (best-effort)
      await SocialActivityService.onAlbumPhotoAdded(
        userId: widget.userId,
        displayName: widget.displayName,
        imageUrl: imageUrl,
        caption: caption,
      );

      await _loadPhotos();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('✅ Đã thêm ảnh vào album!')));
      }
    } catch (e) {
      debugPrint('[AlbumTab] Upload error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Lỗi upload: $e'),
            backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _openFullScreen(int initialIndex) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => _FullScreenGallery(
        photos: _photos,
        initialIndex: initialIndex,
        onDelete: widget.isOwnProfile ? _deletePhoto : null,
      ),
    ));
  }

  Future<void> _deletePhoto(String photoId, String imageUrl) async {
    try {
      // 1. Delete from album
      await _supabase.from('user_albums').delete().eq('id', photoId);
      
      // 2. Sync Delete: find and delete the auto-post matching this image
      await _supabase.from('feed_posts').delete().eq('image_url', imageUrl);

      // 3. Delete from storage
      final uri = Uri.tryParse(imageUrl);
      if (uri != null) {
        final parts = uri.path.split('/user-albums/');
        if (parts.length > 1) {
          await _supabase.storage
              .from('user-albums')
              .remove([parts.last]);
        }
      }
      await _loadPhotos();
      if (mounted) {
        Navigator.of(context).maybePop();
      }
    } catch (e) {
      debugPrint('[AlbumTab] Delete error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Stack(
      children: [
        if (_photos.isEmpty)
          Center(
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_library_outlined,
                      size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 14),
                  const Text('Chưa có ảnh nào.',
                      style: TextStyle(color: Colors.grey, fontSize: 15)),
                  if (widget.isOwnProfile) ...[
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _addPhoto,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('Thêm ảnh đầu tiên'),
                    ),
                  ],
                ]),
          )
        else
          RefreshIndicator(
            onRefresh: _loadPhotos,
            child: GridView.builder(
              padding: const EdgeInsets.all(2),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 2,
                mainAxisSpacing: 2,
              ),
              itemCount: _photos.length,
              itemBuilder: (_, i) {
                final p = _photos[i];
                return GestureDetector(
                  onTap: () => _openFullScreen(i),
                  child: Hero(
                    tag: 'album_${p.id}',
                    child: CachedNetworkImage(
                      imageUrl: p.imageUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: Colors.grey.shade100),
                      errorWidget: (_, __, ___) =>
                          const Icon(Icons.broken_image, color: Colors.grey),
                    ),
                  ),
                );
              },
            ),
          ),

        // FAB for own profile
        if (widget.isOwnProfile)
          Positioned(
            bottom: 16,
            right: 16,
            child: FloatingActionButton(
              onPressed: _uploading ? null : _addPhoto,
              backgroundColor: ModernTheme.accentGreen,
              child: _uploading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.add_photo_alternate_rounded,
                      color: Colors.white),
            ),
          ),
      ],
    );
  }
}

// ── Full-screen Gallery ───────────────────────────────────────────
class _FullScreenGallery extends StatefulWidget {
  final List<AlbumPhoto> photos;
  final int initialIndex;
  final void Function(String id, String url)? onDelete;

  const _FullScreenGallery({
    required this.photos,
    required this.initialIndex,
    this.onDelete,
  });

  @override
  State<_FullScreenGallery> createState() => _FullScreenGalleryState();
}

class _FullScreenGalleryState extends State<_FullScreenGallery> {
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_current];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(
          photo.caption?.isNotEmpty == true
              ? photo.caption!
              : '${_current + 1} / ${widget.photos.length}',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          if (widget.onDelete != null)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.red),
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Xóa ảnh?'),
                    content: const Text('Ảnh sẽ bị xóa vĩnh viễn.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('Hủy')),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Xóa',
                            style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  widget.onDelete!(photo.id, photo.imageUrl);
                }
              },
            ),
        ],
      ),
      body: PhotoViewGallery.builder(
        itemCount: widget.photos.length,
        pageController:
            PageController(initialPage: widget.initialIndex),
        onPageChanged: (i) => setState(() => _current = i),
        builder: (_, i) {
          final p = widget.photos[i];
          return PhotoViewGalleryPageOptions(
            imageProvider: CachedNetworkImageProvider(p.imageUrl),
            heroAttributes: PhotoViewHeroAttributes(tag: 'album_${p.id}'),
            minScale: PhotoViewComputedScale.contained,
            maxScale: PhotoViewComputedScale.covered * 3,
          );
        },
        backgroundDecoration: const BoxDecoration(color: Colors.black),
        loadingBuilder: (_, __) => const Center(
          child: CircularProgressIndicator(color: Colors.white54),
        ),
      ),
    );
  }
}
