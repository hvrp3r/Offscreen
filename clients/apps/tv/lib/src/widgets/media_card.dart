import 'package:flutter/material.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

class MediaCard extends StatelessWidget {
  const MediaCard({
    required this.title,
    this.subtitle,
    this.posterUrl,
    this.license,
    this.kind = 'movie',
    this.onSelect,
    this.autofocus = false,
    this.width = 150,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Uri? posterUrl;
  final String? license;
  final String kind;
  final VoidCallback? onSelect;
  final bool autofocus;
  final double width;

  @override
  Widget build(BuildContext context) {
    final isSquare = kind == 'album' || kind == 'artist';
    final height = isSquare ? width : width * 1.5;
    final colors = gradientForKind(kind);
    final icon = iconForKind(kind);
    final placeholder = Center(
      child: Icon(icon, size: width * 0.3, color: Colors.white.withAlpha(40)),
    );
    final secondary = TextStyle(
      color: Colors.white.withAlpha(160),
      fontSize: 13,
    );

    return FocusableItem(
      autofocus: autofocus,
      onSelect: onSelect ?? () {},
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: SizedBox(
        width: width,
        height: height,
        child: ClipRRect(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
                ),
                child: const SizedBox.expand(),
              ),
              if (posterUrl == null)
                placeholder
              else
                Image.network(
                  posterUrl.toString(),
                  fit: BoxFit.contain,
                  alignment: Alignment.topCenter,
                  cacheWidth: 2 * width.toInt(),
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => placeholder,
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: height * 0.45,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withAlpha(200)],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: secondary,
                      ),
                    ],
                    if (license != null)
                      Text(
                        license!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: secondary.copyWith(fontSize: 12),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
