import 'dart:io';

import 'package:flutter/painting.dart';

/// Canonical bitmap decode widths and global image cache bounds for Scenema.
///
/// Keeping resize widths centralized allows screens displaying the same local
/// file (e.g. Home grid and Detail poster) to share a single decoded cache key
/// and lets edit flows evict every cached bucket cleanly.
class AppImageCache {
  const AppImageCache._();

  static const int posterCardWidth = 360;
  static const int detailBackdropBlurWidth = 160;
  static const int tmdbSearchThumbWidth = 180;
  static const int formPickedPreviewWidth = 360;
  static const int mascotAvatarWidth = 144;
  static const int mascotHeroWidth = 480;

  static const int maxCacheBytes = 64 << 20; // 64 MB
  static const int maxCacheEntries = 120;

  static const List<int> fileResizeBuckets = <int>[
    posterCardWidth,
    detailBackdropBlurWidth,
  ];

  /// Best-effort eviction of both the unresized [FileImage] and every canonical
  /// [ResizeImage] bucket for [file].
  static Future<void> evictFileAndBuckets(File file) async {
    final base = FileImage(file);
    try {
      await base.evict();
    } catch (_) {
      // Cache eviction is best-effort and must not fail a completed save.
    }
    for (final width in fileResizeBuckets) {
      try {
        await ResizeImage(base, width: width).evict();
      } catch (_) {
        // Cache eviction is best-effort and must not fail a completed save.
      }
    }
  }
}
