import 'package:flutter/material.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

/// One line of a list of episodes or tracks.
class ListRow extends StatelessWidget {
  const ListRow({
    required this.title,
    required this.onSelect,
    this.number,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.autofocus = false,
    this.focusNode,
    super.key,
  });

  final String title;
  final VoidCallback onSelect;
  final int? number;
  final String? subtitle;

  /// Shown in place of [number].
  final IconData? icon;

  final bool selected;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final secondary = TextStyle(
      color: Colors.white.withAlpha(170),
      fontSize: 14,
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        child: FocusableItem(
          focusNode: focusNode,
          autofocus: autofocus,
          onSelect: onSelect,
          focusScale: 1.02,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: selected
                  ? offscreenPurple.withAlpha(60)
                  : const Color(0x14FFFFFF),
              borderRadius: const BorderRadius.all(Radius.circular(6)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: icon != null
                      ? Icon(icon, size: 24, color: Colors.white)
                      : Text(number?.toString() ?? '', style: secondary),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle case final subtitle?
                          when subtitle.isNotEmpty)
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: secondary,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
