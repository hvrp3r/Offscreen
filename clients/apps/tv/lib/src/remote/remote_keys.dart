import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:offscreen_api/offscreen_api.dart';

/// Turns the buttons of a phone into the keys of a TV remote, so that every
/// screen answers to both in the same way.
class RemoteKeys {
  RemoteKeys() {
    FocusManager.instance.addListener(_remember);
    _remember();
  }

  static const _keys = {
    NavigationKey.up: (LogicalKeyboardKey.arrowUp, PhysicalKeyboardKey.arrowUp),
    NavigationKey.down: (
      LogicalKeyboardKey.arrowDown,
      PhysicalKeyboardKey.arrowDown,
    ),
    NavigationKey.left: (
      LogicalKeyboardKey.arrowLeft,
      PhysicalKeyboardKey.arrowLeft,
    ),
    NavigationKey.right: (
      LogicalKeyboardKey.arrowRight,
      PhysicalKeyboardKey.arrowRight,
    ),
    NavigationKey.select: (
      LogicalKeyboardKey.select,
      PhysicalKeyboardKey.select,
    ),
    NavigationKey.back: (LogicalKeyboardKey.escape, PhysicalKeyboardKey.escape),
  };

  FocusNode? _lastFocus;

  void dispose() => FocusManager.instance.removeListener(_remember);

  /// Returns whether something on screen used the key.
  bool press(NavigationKey key) {
    _restoreFocus();
    final (logical, physical) = _keys[key]!;
    final event = KeyDownEvent(
      logicalKey: logical,
      physicalKey: physical,
      timeStamp: Duration.zero,
    );
    // The same walk as the focus manager does for a key of the device.
    var node = FocusManager.instance.primaryFocus;
    while (node != null) {
      switch (node.onKeyEvent?.call(node, event)) {
        case KeyEventResult.handled:
          return true;
        case KeyEventResult.skipRemainingHandlers:
          return false;
        case KeyEventResult.ignored || null:
          node = node.parent;
      }
    }
    return false;
  }

  void _remember() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus != FocusManager.instance.rootScope) {
      _lastFocus = focus;
    }
  }

  // A desktop window that is not the active one gives its focus up.
  void _restoreFocus() {
    final manager = FocusManager.instance;
    final last = _lastFocus;
    if (manager.primaryFocus == manager.rootScope && last?.context != null) {
      last!.requestFocus();
      manager.applyFocusChangesIfNeeded();
    }
  }
}
