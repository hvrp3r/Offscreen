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
    super.key,
  });

  final List<TvDestination> destinations;
  final List<Widget> screens;

  @override
  State<TvShell> createState() => TvShellState();
}

class TvShellState extends State<TvShell> {
  int _selectedIndex = 0;
  final FocusNode _railFocusNode = FocusNode(debugLabel: 'rail');

  @override
  void dispose() {
    _railFocusNode.dispose();
    super.dispose();
  }

  void _selectIndex(int index) {
    setState(() => _selectedIndex = index);
  }

  KeyEventResult _handleBackKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.goBack ||
        event.logicalKey == LogicalKeyboardKey.browserBack) {
      if (!_railFocusNode.hasFocus && !_railHasFocus()) {
        _railFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  bool _railHasFocus() {
    return _railFocusNode.hasFocus ||
        (_railFocusNode.children.any((child) => child.hasPrimaryFocus));
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: _handleBackKey,
      child: Scaffold(
        body: Row(
          children: [
            _TvRail(
              focusNode: _railFocusNode,
              destinations: widget.destinations,
              selectedIndex: _selectedIndex,
              onSelected: _selectIndex,
            ),
            const VerticalDivider(width: 1),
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
    required this.focusNode,
    required this.destinations,
    required this.selectedIndex,
    required this.onSelected,
  });

  final FocusNode focusNode;
  final List<TvDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return FocusTraversalGroup(
      child: Container(
        width: 100,
        color: colorScheme.surface,
        child: Column(
          children: [
            const SizedBox(height: 24),
            for (var i = 0; i < destinations.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
                child: _RailItem(
                  focusNode: i == 0 ? focusNode : null,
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
          borderRadius: const BorderRadius.all(Radius.circular(16)),
          child: Container(
            width: 80,
            height: 64,
            decoration: BoxDecoration(
              color: widget.selected
                  ? offscreenPurple.withAlpha(40)
                  : Colors.transparent,
              borderRadius: const BorderRadius.all(Radius.circular(16)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  color: widget.selected
                      ? offscreenPurple
                      : colorScheme.onSurface.withAlpha(180),
                  size: 28,
                ),
                const SizedBox(height: 2),
                Text(
                  widget.destination.label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: widget.selected
                        ? offscreenPurple
                        : colorScheme.onSurface.withAlpha(180),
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
