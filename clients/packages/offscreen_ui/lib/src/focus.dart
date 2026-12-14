import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

class FocusRing extends StatelessWidget {
  const FocusRing({
    required this.focused,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    super.key,
  });

  final bool focused;
  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: focused ? offscreenPurple : Colors.transparent,
          width: 2.5,
        ),
        boxShadow: focused
            ? [
                BoxShadow(
                  color: offscreenPurple.withAlpha(60),
                  blurRadius: 12,
                  spreadRadius: 1,
                ),
              ]
            : [],
      ),
      child: child,
    );
  }
}

class FocusableItem extends StatefulWidget {
  const FocusableItem({
    required this.onSelect,
    required this.child,
    this.autofocus = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.focusScale = 1.05,
    this.focusNode,
    super.key,
  });

  final FocusNode? focusNode;
  final VoidCallback onSelect;
  final Widget child;
  final bool autofocus;
  final BorderRadius borderRadius;
  final double focusScale;

  @override
  State<FocusableItem> createState() => _FocusableItemState();
}

class _FocusableItemState extends State<FocusableItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (hasFocus) => setState(() => _focused = hasFocus),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? widget.focusScale : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: FocusRing(
            focused: _focused,
            borderRadius: widget.borderRadius,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
