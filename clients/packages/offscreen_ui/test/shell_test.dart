import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

Widget _buildShell({Widget? home}) {
  return MaterialApp(
    theme: offscreenDarkTheme(),
    home: TvShell(
      destinations: const [
        TvDestination(
          icon: Icons.home_outlined,
          selectedIcon: Icons.home,
          label: 'Home',
        ),
        TvDestination(
          icon: Icons.video_library_outlined,
          selectedIcon: Icons.video_library,
          label: 'Library',
        ),
        TvDestination(
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          label: 'Settings',
        ),
      ],
      screens: [
        home ?? const Center(key: Key('home'), child: Text('Home Screen')),
        const Center(key: Key('library'), child: Text('Library Screen')),
        const Center(key: Key('settings'), child: Text('Settings Screen')),
      ],
    ),
  );
}

void main() {
  testWidgets('only the current section is highlighted in the rail', (
    tester,
  ) async {
    await tester.pumpWidget(_buildShell());
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    final homeIcon = tester.widget<Icon>(find.byIcon(Icons.home_outlined));
    final libraryIcon = tester.widget<Icon>(
      find.byIcon(Icons.video_library),
    );
    expect(homeIcon.color, isNot(offscreenPurple));
    expect(libraryIcon.color, offscreenPurple);
  });

  testWidgets('shell shows all rail destinations', (tester) async {
    await tester.pumpWidget(_buildShell());

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('home screen is visible by default', (tester) async {
    await tester.pumpWidget(_buildShell());

    expect(find.text('Home Screen'), findsOneWidget);
  });

  testWidgets('arrow down then enter switches to library', (tester) async {
    await tester.pumpWidget(_buildShell());
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    expect(stack.index, 1);
  });

  testWidgets('arrow down twice then enter switches to settings', (
    tester,
  ) async {
    await tester.pumpWidget(_buildShell());
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    expect(stack.index, 2);
  });

  testWidgets('tap on rail item switches screen', (tester) async {
    await tester.pumpWidget(_buildShell());

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    expect(stack.index, 1);
  });

  testWidgets('arrows move into the content, escape returns to the rail', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildShell(
        home: Center(
          child: FocusableItem(onSelect: () {}, child: const Text('Card')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    bool focused(String label) =>
        Focus.of(tester.element(find.text(label))).hasPrimaryFocus;

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focused('Card'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(focused('Home'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(focused('Card'), isTrue);
  });
}
