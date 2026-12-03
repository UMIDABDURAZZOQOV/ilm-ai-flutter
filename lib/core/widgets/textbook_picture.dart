import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Where lesson pictures are served from when a lesson gives a relative
/// path. The server normally sends full URLs; this is the fallback.
const mediaBaseUrl = String.fromEnvironment(
  'MEDIA_BASE_URL',
  defaultValue: 'https://umidabdurazzoqov.github.io/ilm-ai-media/',
);

/// A picture from the textbook in a lesson card or question.
///
/// Spec: `{"kind": "image", "src": "...webp", "width": 1085, "height": 821}`.
/// The box keeps the picture's shape before it loads (no jump), the file is
/// cached on the device, and a tap opens it full screen with pinch-to-zoom.
/// Book pictures are drawn on white paper, so they keep a white mat in the
/// dark theme too.
class TextbookPicture extends StatelessWidget {
  const TextbookPicture({super.key, required this.spec, this.maxHeight = 380});

  final Map<String, dynamic> spec;
  final double maxHeight;

  static String urlOf(Map<String, dynamic> spec) {
    final src = '${spec['src'] ?? ''}';
    if (src.startsWith('https://')) return src;
    return mediaBaseUrl + src.replaceFirst(RegExp(r'^/+'), '');
  }

  double get _ratio {
    final w = (spec['width'] as num?)?.toDouble() ?? 4;
    final h = (spec['height'] as num?)?.toDouble() ?? 3;
    return w > 0 && h > 0 ? w / h : 4 / 3;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!.colors;
    final url = urlOf(spec);
    final alt = spec['alt'] ?? spec['caption'];
    return LayoutBuilder(
      builder: (context, constraints) {
        var width = constraints.maxWidth;
        if (width / _ratio > maxHeight) width = maxHeight * _ratio;
        return Center(
          child: Semantics(
            image: true,
            label: alt is String ? alt : null,
            button: true,
            child: GestureDetector(
              onTap: () => Navigator.of(context).push(
                PageRouteBuilder<void>(
                  opaque: false,
                  barrierColor: Colors.black87,
                  pageBuilder: (_, _, _) => _PictureViewer(url: url),
                  transitionsBuilder: (_, animation, _, child) =>
                      FadeTransition(opacity: animation, child: child),
                ),
              ),
              child: Hero(
                tag: url,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: Colors.white,
                    child: SizedBox(
                      width: width,
                      height: width / _ratio,
                      child: CachedNetworkImage(
                        imageUrl: url,
                        fit: BoxFit.contain,
                        fadeInDuration: const Duration(milliseconds: 180),
                        placeholder: (_, _) => ColoredBox(
                          color: colors.border.withValues(alpha: 0.35),
                        ),
                        errorWidget: (_, _, _) => Center(
                          child: Icon(
                            Icons.image_not_supported_outlined,
                            color: colors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PictureViewer extends StatelessWidget {
  const _PictureViewer({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).maybePop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Center(
                    child: Hero(
                      tag: url,
                      child: ColoredBox(
                        color: Colors.white,
                        child: CachedNetworkImage(
                          imageUrl: url,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
