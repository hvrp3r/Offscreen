import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

/// A free film with its poster, its title, who made it and its license.
class FilmCard extends StatelessWidget {
  const FilmCard({
    required this.film,
    required this.onSelect,
    this.focusNode,
    super.key,
  });

  static const width = 220.0;
  static const height = 272.0;
  static const _posterHeight = 150.0;

  final ContentItem film;
  final VoidCallback onSelect;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final details = [if (film.year != null) film.year.toString(), ?film.credit];
    final secondary = TextStyle(
      color: Colors.white.withAlpha(170),
      fontSize: 13,
      height: 1.3,
    );
    final placeholder = Center(
      child: Icon(
        iconForKind('movie'),
        size: 48,
        color: Colors.white.withAlpha(60),
      ),
    );

    return Semantics(
      button: true,
      child: FocusableItem(
        focusNode: focusNode,
        onSelect: onSelect,
        child: SizedBox(
          width: width,
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.all(Radius.circular(6)),
                child: Container(
                  width: width,
                  height: _posterHeight,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradientForKind('movie'),
                    ),
                  ),
                  child: film.posterUrl == null
                      ? placeholder
                      : Image.network(
                          film.posterUrl.toString(),
                          fit: BoxFit.contain,
                          cacheHeight: 2 * _posterHeight.toInt(),
                          excludeFromSemantics: true,
                          errorBuilder: (_, _, _) => placeholder,
                        ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        film.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                      const Spacer(),
                      if (details.isNotEmpty)
                        Text(
                          details.join('  ·  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                      Text(
                        film.licenseName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: secondary,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
