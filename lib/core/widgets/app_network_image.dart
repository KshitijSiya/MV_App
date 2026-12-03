// lib/core/widgets/app_network_image.dart

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mv_app/core/constants/app_limits.dart';

/// The one cache for Cloudinary photos: kept 30 days, at most 200 files
/// (D13, CONVENTIONS §1). On Android the files live on the device; on web the
/// browser's own cache is used.
class AppImageCache {
  AppImageCache._();

  static const String _key = 'mvPhotoCache';

  static final CacheManager instance = CacheManager(
    Config(
      _key,
      stalePeriod: AppLimits.photoCacheStalePeriod,
      maxNrOfCacheObjects: AppLimits.photoCacheMaxFiles,
    ),
  );
}

/// Shows a Cloudinary photo through the shared cache, so photos already
/// viewed still show offline. Pass a sized URL from
/// `StorageService.getOptimizedImageUrl`.
///
/// While loading it shows a spinner; if the photo can't be loaded (for
/// example offline and never opened before) it shows a placeholder, never an
/// error.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.placeholderHeight = 200,
  });

  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;

  /// Height of the loading / error placeholder when [height] isn't set.
  final double placeholderHeight;

  @override
  Widget build(BuildContext context) {
    final boxHeight = height ?? placeholderHeight;
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: AppImageCache.instance,
      fit: fit,
      width: width,
      height: height,
      fadeInDuration: const Duration(milliseconds: 150),
      placeholder: (context, _) => SizedBox(
        width: width,
        height: boxHeight,
        child: const Center(child: CircularProgressIndicator()),
      ),
      errorWidget: (context, _, __) => Container(
        width: width,
        height: boxHeight,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.image_not_supported_outlined,
                size: 40, color: Theme.of(context).colorScheme.onSurfaceVariant),
            const SizedBox(height: 6),
            Text(
              'Photo not available offline',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
