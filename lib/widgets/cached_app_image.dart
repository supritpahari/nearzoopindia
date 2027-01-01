import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../src/image_cache.dart';

/// Network image backed by the persistent disk cache
/// ([appImageCacheManager]) instead of refetching on every build /
/// app launch. Falls back to [errorWidget] on failure (and shows
/// [placeholderWidget] while loading), matching the previous
/// `Image.network(errorBuilder:)` behaviour at each call site.
class CachedAppImage extends StatelessWidget {
  const CachedAppImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit,
    this.placeholderWidget,
    this.errorWidget,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Widget? placeholderWidget;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    // Decode at display size × DPR instead of full resolution —
    // a 2000px shop photo shown at 112px costs ~16× the memory
    // otherwise, per card on screen.
    final double dpr = MediaQuery.devicePixelRatioOf(context);
    final int? memW = width == null ? null : (width! * dpr).ceil();
    final int? memH = height == null ? null : (height! * dpr).ceil();
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: appImageCacheManager,
      width: width,
      height: height,
      fit: fit,
      memCacheWidth: memW,
      memCacheHeight: memH,
      placeholder: (_, _) =>
          placeholderWidget ?? SizedBox(width: width, height: height),
      errorWidget: (_, _, _) => errorWidget ?? const SizedBox.shrink(),
    );
  }
}
