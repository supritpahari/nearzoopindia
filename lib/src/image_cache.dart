import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Persistent on-disk cache for remote images (profile photos, shop
/// photos). Entries live 30 days and the cache caps at 250 objects —
/// images are revalidated by URL, so a changed photo (new URL) loads
/// fresh while unchanged ones never hit the network again.
final CacheManager appImageCacheManager = CacheManager(
  Config(
    'nearzoop_images',
    stalePeriod: const Duration(days: 30),
    maxNrOfCacheObjects: 250,
  ),
);

/// Evicts [url] so the next load fetches it again — used after a
/// profile-picture re-upload, whose download URL stays the same.
Future<void> evictCachedImage(String url) async {
  if (url.isEmpty) return;
  try {
    await appImageCacheManager.removeFile(url);
  } catch (_) {}
}
