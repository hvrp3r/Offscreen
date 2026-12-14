import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'focus.dart';
import 'theme.dart';

class TvButton extends StatelessWidget {
  const TvButton({
    required this.label,
    required this.onSelect,
    this.icon,
    this.autofocus = false,
    this.focusNode,
    super.key,
  });

  final String label;
  final VoidCallback onSelect;
  final IconData? icon;
  final bool autofocus;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: FocusableItem(
        focusNode: focusNode,
        autofocus: autofocus,
        onSelect: onSelect,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: Color(0x14FFFFFF),
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 22, color: Colors.white),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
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

class TvTextField extends StatelessWidget {
  const TvTextField({
    required this.controller,
    required this.label,
    this.autofocus = false,
    this.obscureText = false,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final bool obscureText;

  /// Called on Enter. Without it, Enter moves to the next control.
  final VoidCallback? onSubmitted;

  // A text field keeps the up and down arrows for its cursor, which would trap
  // a remote control user inside it.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      _ => null,
    };
    if (direction == null || event is KeyUpEvent) return KeyEventResult.ignored;

    FocusManager.instance.primaryFocus?.focusInDirection(direction);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final submit = onSubmitted;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      child: TextField(
        controller: controller,
        autofocus: autofocus,
        obscureText: obscureText,
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: submit == null
            ? TextInputAction.next
            : TextInputAction.done,
        // Keeps the focus on the field, the default would drop it.
        onEditingComplete: submit == null ? null : () {},
        onSubmitted: submit == null ? null : (_) => submit(),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          focusedBorder: const OutlineInputBorder(
            borderSide: BorderSide(color: offscreenPurple, width: 2.5),
          ),
        ),
      ),
    );
  }
}

/// Leaves the current route on the Back key of a remote or keyboard.
class TvBackScope extends StatelessWidget {
  const TvBackScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.escape ||
                event.logicalKey == LogicalKeyboardKey.goBack ||
                event.logicalKey == LogicalKeyboardKey.browserBack)) {
          Navigator.of(context).maybePop();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: child,
    );
  }
}
