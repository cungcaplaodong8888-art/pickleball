import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/theme/modern_theme.dart';
import '../../../core/utils/image_helper.dart';

class MatchCoverPicker extends StatefulWidget {
  final String? imageUrl;
  final ValueChanged<String?> onChanged;
  final ValueChanged<bool>? onUploadingChanged;

  const MatchCoverPicker({
    super.key,
    required this.imageUrl,
    required this.onChanged,
    this.onUploadingChanged,
  });

  @override
  State<MatchCoverPicker> createState() => _MatchCoverPickerState();
}

class _MatchCoverPickerState extends State<MatchCoverPicker> {
  bool _uploading = false;

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    try {
      setState(() => _uploading = true);
      widget.onUploadingChanged?.call(true);

      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (file == null) return;

      final bytes = await ImageHelper.resizePostImage(file);
      if (bytes == null) {
        throw Exception('Cannot process image. Please try another file.');
      }

      final path = 'match-covers/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await Supabase.instance.client.storage.from('post-images').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              upsert: true,
              contentType: 'image/jpeg',
            ),
          );
      final url =
          Supabase.instance.client.storage.from('post-images').getPublicUrl(path);
      widget.onChanged(url);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e'),
          backgroundColor: Colors.redAccent,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
        widget.onUploadingChanged?.call(false);
      }
    }
  }

  void _clear() {
    widget.onChanged(null);
  }

  @override
  Widget build(BuildContext context) {
    final hasImage = widget.imageUrl?.isNotEmpty == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ROOM COVER',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.1,
            color: ModernTheme.neonCyan.withValues(alpha: 0.92),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Upload a room image to give the match card a premium visual anchor.',
          style: TextStyle(
            fontSize: 13,
            height: 1.35,
            color: Colors.white.withValues(alpha: 0.78),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: _uploading ? null : _pickAndUpload,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 172,
            decoration: BoxDecoration(
              color: const Color(0xFF0A121A),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: hasImage
                    ? ModernTheme.neonCyan.withValues(alpha: 0.34)
                    : Colors.white.withValues(alpha: 0.12),
                width: 1.1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 26,
                  offset: const Offset(0, 14),
                ),
                BoxShadow(
                  color: ModernTheme.neonCyan.withValues(alpha: hasImage ? 0.10 : 0.05),
                  blurRadius: 22,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasImage)
                    CachedNetworkImage(
                      imageUrl: widget.imageUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => _emptyStateBackground(),
                      placeholder: (_, __) => _emptyStateBackground(),
                    )
                  else
                    _emptyStateBackground(),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: hasImage
                              ? [
                                  const Color(0xA60A121A),
                                  const Color(0xC20A1119),
                                  const Color(0xEA05090E),
                                ]
                              : [
                                  const Color(0xF314202C),
                                  const Color(0xEE0B141D),
                                  const Color(0xF404090E),
                                ],
                          stops: const [0.0, 0.48, 1.0],
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                          colors: [
                            ModernTheme.neonCyan.withValues(alpha: 0.14),
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.18),
                          ],
                          stops: const [0.0, 0.30, 1.0],
                        ),
                      ),
                    ),
                  ),
                  if (hasImage)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _IconPill(
                            icon: Icons.refresh_rounded,
                            onTap: _uploading ? null : _pickAndUpload,
                          ),
                          const SizedBox(width: 8),
                          _IconPill(
                            icon: Icons.close_rounded,
                            onTap: _uploading ? null : _clear,
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                    child: _uploading
                        ? const Center(
                            child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: Colors.white,
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.32),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.10),
                                  ),
                                ),
                                child: Text(
                                  hasImage ? 'ACTIVE COVER' : 'OPTIONAL IMAGE',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.92),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.9,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(
                                hasImage
                                    ? Icons.photo_camera_back_rounded
                                    : Icons.add_photo_alternate_outlined,
                                size: 34,
                                color: Colors.white.withValues(alpha: 0.94),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                hasImage
                                    ? 'Tap to replace room image'
                                    : 'Choose a room image',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                hasImage
                                    ? 'This image will be used on both owner and player match cards.'
                                    : 'If you skip this step, the app still creates the room normally.',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.76),
                                  fontSize: 12,
                                  height: 1.4,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'No image selected: room creation still works and the card falls back safely.',
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            color: Colors.white.withValues(alpha: 0.68),
          ),
        ),
      ],
    );
  }

  Widget _emptyStateBackground() {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF132231),
            const Color(0xFF0A1119),
            ModernTheme.neonCyan.withValues(alpha: 0.08),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            right: -18,
            top: -22,
            child: Icon(
              Icons.sports_tennis_rounded,
              size: 92,
              color: Colors.white.withValues(alpha: 0.06),
            ),
          ),
          Positioned(
            left: 18,
            bottom: 18,
            child: Text(
              'MATCH VISUAL',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.16),
                fontSize: 19,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IconPill extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _IconPill({required this.icon, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withValues(alpha: 0.42),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(
            icon,
            size: 18,
            color: Colors.white.withValues(alpha: 0.94),
          ),
        ),
      ),
    );
  }
}
