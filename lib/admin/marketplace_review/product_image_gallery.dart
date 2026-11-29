import 'package:flutter/material.dart';

import 'product_review_api.dart';

const _ink = Color(0xFF12372A);
const _muted = Color(0xFF667085);
const _brand = Color(0xFF08783E);
const _line = Color(0xFFE4E9E6);
const _wash = Color(0xFFEFF4F1);

/// Network image with skeleton loading, honest broken state and a retry that
/// evicts the failed cache entry before re-requesting.
class ReviewNetworkImage extends StatefulWidget {
  const ReviewNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.compact = false,
  });

  final String url;
  final BoxFit fit;
  final bool compact;

  @override
  State<ReviewNetworkImage> createState() => _ReviewNetworkImageState();
}

class _ReviewNetworkImageState extends State<ReviewNetworkImage> {
  int _attempt = 0;

  Future<void> _retry() async {
    await NetworkImage(widget.url).evict();
    if (mounted) setState(() => _attempt++);
  }

  @override
  Widget build(BuildContext context) {
    return Image.network(
      widget.url,
      key: ValueKey('${widget.url}#$_attempt'),
      fit: widget.fit,
      gaplessPlayback: false,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          key: const Key('review-image-loading'),
          color: _wash,
          alignment: Alignment.center,
          child: widget.compact
              ? null
              : const Text('Loading photo',
                  style: TextStyle(color: _muted, fontSize: 12)),
        );
      },
      errorBuilder: (context, error, stack) => Container(
        key: const Key('review-image-broken'),
        color: const Color(0xFFFBEFED),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(6),
        child: widget.compact
            // A thumbnail tap must select the photo, even when it is broken.
            // Retry belongs to the selected large preview, not a nested button
            // that absorbs the thumbnail's selection gesture.
            ? const Icon(Icons.broken_image_outlined,
                color: Color(0xFFB42318), semanticLabel: 'Photo unavailable')
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.broken_image_outlined,
                      color: Color(0xFFB42318), size: 32),
                  const SizedBox(height: 6),
                  const Text('Photo could not be loaded',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color(0xFFB42318),
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    key: const Key('review-image-retry'),
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry'),
                  ),
                ],
              ),
      ),
    );
  }
}

/// Large primary photo plus a lazily built strip of additional photos.
class ProductImageGallery extends StatefulWidget {
  const ProductImageGallery({super.key, required this.images});
  final List<ReviewImage> images;

  @override
  State<ProductImageGallery> createState() => _ProductImageGalleryState();
}

class _ProductImageGalleryState extends State<ProductImageGallery> {
  int _selected = 0;

  @override
  void didUpdateWidget(covariant ProductImageGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selected >= widget.images.length) _selected = 0;
  }

  void _enlarge(ReviewImage image, int index) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xEE0B1F17),
      builder: (_) => ReviewImageViewer(
        image: image,
        index: index,
        total: widget.images.length,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return Container(
        key: const Key('review-gallery-empty'),
        height: 220,
        decoration: BoxDecoration(
          color: _wash,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _line),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(20),
        child: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hide_image_outlined, size: 40, color: _muted),
            SizedBox(height: 10),
            Text('No photos submitted',
                style: TextStyle(fontWeight: FontWeight.w700, color: _ink)),
            SizedBox(height: 4),
            Text(
              'This product has no image on record. Request a better image '
              'before approving.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted),
            ),
          ],
        ),
      );
    }

    final image = widget.images[_selected];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: 'Enlarge photo ${_selected + 1}',
          child: GestureDetector(
            key: const Key('review-main-image'),
            onTap: () => _enlarge(image, _selected),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: _wash,
                      child: ReviewNetworkImage(
                        url: cloudinaryPreviewUrl(image.url, 1200),
                        fit: BoxFit.contain,
                      ),
                    ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: _Tag(_selected == 0
                          ? 'Primary photo'
                          : 'Photo ${_selected + 1}'),
                    ),
                    const Positioned(
                      right: 10,
                      bottom: 10,
                      child: _Tag('Tap to enlarge', icon: Icons.zoom_in),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ImageMetadataLine(image: image),
        if (widget.images.length > 1) ...[
          const SizedBox(height: 12),
          Text('${widget.images.length} photos submitted',
              style: const TextStyle(
                  color: _muted, fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              key: const Key('review-gallery-strip'),
              scrollDirection: Axis.horizontal,
              itemCount: widget.images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final selected = index == _selected;
                return GestureDetector(
                  key: Key('review-thumb-$index'),
                  onTap: () => setState(() => _selected = index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 76,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? _brand : _line,
                        width: selected ? 2.5 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: ReviewNetworkImage(
                        url: cloudinaryPreviewUrl(
                            widget.images[index].url, 200),
                        compact: true,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class ImageMetadataLine extends StatelessWidget {
  const ImageMetadataLine({super.key, required this.image});
  final ReviewImage image;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (image.hasOriginalDimensions)
        'Original ${image.width} x ${image.height} px'
      else
        'Original dimensions not recorded',
      if (image.bytes != null) formatBytes(image.bytes!),
      if (image.format != null && image.format!.isNotEmpty)
        image.format!.toUpperCase(),
    ];
    return Text(
      parts.join('  |  '),
      key: const Key('review-image-metadata'),
      style: const TextStyle(color: _muted, fontSize: 12.5),
    );
  }
}

/// Full-size viewer. Loads the original URL only when opened.
class ReviewImageViewer extends StatelessWidget {
  const ReviewImageViewer({
    super.key,
    required this.image,
    required this.index,
    required this.total,
  });

  final ReviewImage image;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: const Color(0xFF0B1F17),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Photo ${index + 1} of $total, original file',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        const Text('Pinch or scroll to zoom. Drag to pan.',
                            style: TextStyle(
                                color: Color(0xFFB7C9C0), fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('review-viewer-close'),
                    tooltip: 'Close',
                    color: Colors.white,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                key: const Key('review-image-viewer'),
                minScale: 1,
                maxScale: 6,
                child: Center(
                  child: ReviewNetworkImage(
                    url: image.url,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC12372A),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.white),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
