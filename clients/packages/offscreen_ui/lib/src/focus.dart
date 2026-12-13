import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

class FocusRing extends StatelessWidget {
  const FocusRing({
    required this.focused,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    super.key,
  });

  final bool focused;
  final Widget child;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: focused ? offscreenPurple : Colors.transparent,
          width: 4,
        ),
        boxShadow: focused
            ? [
                BoxShadow(
                  color: offscreenPurple.withAlpha(100),
                  blurRadius: 16,
                  spreadRadius: 2,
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
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    super.key,
  });

  final VoidCallback onSelect;
  final Widget child;
  final bool autofocus;
  final BorderRadius borderRadius;

  @override
  State<FocusableItem> createState() => _FocusableItemState();
}

class _FocusableItemState extends State<FocusableItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (hasFocus) => setState(() => _focused = hasFocus),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
                event.logicalKey == LogicalKeyboardKey.select ||
            event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.gameButtonA) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: FocusRing(
          focused: _focused,
          borderRadius: widget.borderRadius,
          child: widget.child,
        ),
      ),
    );
  }
}
