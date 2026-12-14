import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'focus.dart';
import 'theme.dart';

class TvDestination {
  const TvDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

class TvShell extends StatefulWidget {
  const TvShell({
    required this.destinations,
    required this.screens,
    this.onSelected,
    super.key,
  });

  final List<TvDestination> destinations;
  final List<Widget> screens;

  /// Called when a section is chosen on the rail, even the one shown.
  final ValueChanged<int>? onSelected;

  @override
  State<TvShell> createState() => TvShellState();
}

class TvShellState extends State<TvShell> {
  int _selectedIndex = 0;
  late final List<FocusNode> _railNodes = List.generate(
    widget.destinations.length,
    (index) => FocusNode(debugLabel: 'rail-$index'),
  );

  @override
  void dispose() {
    for (final node in _railNodes) {
      node.dispose();
    }
    super.dispose();
  }

  void _selectIndex(int index) {
    setState(() => _selectedIndex = index);
    widget.onSelected?.call(index);
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;

    final vertical = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      _ => null,
    };
    if (vertical != null && !_railHasFocus()) {
      _moveInContent(vertical);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack ||
        event.logicalKey == LogicalKeyboardKey.browserBack) {
      if (!_railHasFocus()) {
        _railNodes[_selectedIndex].requestFocus();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // The rail can reach lower than the content, and would otherwise be the
  // closest target below its last line.
  void _moveInContent(TraversalDirection direction) {
    for (final node in _railNodes) {
      node.skipTraversal = true;
    }
    FocusManager.instance.primaryFocus?.focusInDirection(direction);
    for (final node in _railNodes) {
      node.skipTraversal = false;
    }
  }

  bool _railHasFocus() {
    return _railNodes.any((node) => node.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    // Only listens for keys: it must not be a target for the arrows.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKey,
      child: Scaffold(
        body: Row(
          children: [
            _TvRail(
              focusNodes: _railNodes,
              destinations: widget.destinations,
              selectedIndex: _selectedIndex,
              onSelected: _selectIndex,
            ),
            Expanded(
              child: IndexedStack(
                index: _selectedIndex,
                children: widget.screens,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TvRail extends StatelessWidget {
  const _TvRail({
    required this.focusNodes,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<FocusNode> focusNodes;
  final List<TvDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return FocusTraversalGroup(
      child: SizedBox(
        width: 104,
        child: Column(
          children: [
            const SizedBox(height: 32),
            for (var i = 0; i < destinations.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: _RailItem(
                  focusNode: focusNodes[i],
                  destination: destinations[i],
                  selected: i == selectedIndex,
                  autofocus: i == 0,
                  onSelect: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends StatefulWidget {
  const _RailItem({
    required this.destination,
    required this.selected,
    required this.onSelect,
    this.focusNode,
    this.autofocus = false,
  });

  final TvDestination destination;
  final bool selected;
  final VoidCallback onSelect;
  final FocusNode? focusNode;
  final bool autofocus;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final icon = widget.selected
        ? widget.destination.selectedIcon
        : widget.destination.icon;
    final isActive = widget.selected || _focused;
    final contentColor = widget.selected
        ? offscreenPurple
        : _focused
        ? Colors.white
        : colorScheme.onSurface.withAlpha(140);

    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (hasFocus) => setState(() => _focused = hasFocus),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.gameButtonA)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: FocusRing(
          focused: _focused,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: SizedBox(
            width: 88,
            height: 88,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: contentColor, size: 36),
                const SizedBox(height: 4),
                Text(
                  widget.destination.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                    color: contentColor,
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
