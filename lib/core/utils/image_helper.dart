import 'dart:typed_data';

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

class ImageHelper {
  /// Generic compression helper.
  static Future<Uint8List?> compressImage(
    Uint8List bytes, {
    int maxWidth = 1080,
    int maxHeight = 1080,
    int quality = 75,
  }) async {
    try {
      final compressed = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: maxWidth,
        minHeight: maxHeight,
        quality: quality,
        format: CompressFormat.jpeg,
      );
      return compressed;
    } catch (e) {
      debugPrint('[ImageHelper] Compression error: $e');
      return null;
    }
  }

  /// Optimized for feed posts (1080px, 75% quality)
  static Future<Uint8List?> resizePostImage(XFile file) async {
    final bytes = await file.readAsBytes();
    return compressImage(bytes, maxWidth: 1080, maxHeight: 1080, quality: 75);
  }

  /// Optimized for thumbnails (300px, 60% quality)
  static Future<Uint8List?> resizeThumbnail(XFile file) async {
    final bytes = await file.readAsBytes();
    return compressImage(bytes, maxWidth: 300, maxHeight: 300, quality: 60);
  }

  /// Optimized for album photos (800px, 70% quality, max 2MB)
  static Future<Uint8List?> resizeAlbumPhoto(XFile file) async {
    final bytes = await file.readAsBytes();
    final result = await compressImage(bytes, maxWidth: 800, maxHeight: 800, quality: 70);
    if (result != null && !isWithinLimit(result, limitMb: 2)) return null;
    return result;
  }

  /// Specialized for avatars (256px, 70% quality, max 500KB).
  static Future<Uint8List?> resizeAvatar(XFile file) async {
    final bytes = await file.readAsBytes();
    // First attempt: 70% quality
    var result = await compressImage(bytes, maxWidth: 256, maxHeight: 256, quality: 70);
    // If still > 500KB, try lower quality
    if (result != null && result.lengthInBytes > 500 * 1024) {
      result = await compressImage(bytes, maxWidth: 200, maxHeight: 200, quality: 50);
    }
    if (result != null && !isWithinLimit(result, limitMb: 0.5)) return null;
    return result;
  }

  /// Checks if bytes are within size limit (e.g. 0.5 = 500KB, 5 = 5MB)
  static bool isWithinLimit(Uint8List bytes, {double limitMb = 5}) {
    final sizeInMb = bytes.lengthInBytes / (1024 * 1024);
    return sizeInMb <= limitMb;
  }
}
