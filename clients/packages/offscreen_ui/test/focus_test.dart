import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

void main() {
  testWidgets('FocusRing shows border when focused', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusRing(
              focused: true,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );

    final container = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.border, isNotNull);
    final border = decoration.border! as Border;
    expect(border.top.width, 2.5);
    expect(border.top.color, offscreenPurple);
  });

  testWidgets('FocusRing hides border when not focused', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusRing(
              focused: false,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );

    final container = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final decoration = container.decoration! as BoxDecoration;
    final border = decoration.border! as Border;
    expect(border.top.color, Colors.transparent);
  });

  testWidgets('FocusRing has glow shadow when focused', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FocusRing(
              focused: true,
              child: const SizedBox(width: 100, height: 100),
            ),
          ),
        ),
      ),
    );

    final container = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.boxShadow, isNotEmpty);
    expect(decoration.boxShadow!.first.blurRadius, 12.0);
  });

  testWidgets('FocusableItem calls onSelect on enter key', (tester) async {
    var called = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusableItem(
            autofocus: true,
            onSelect: () => called = true,
            child: const Text('Item'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    expect(called, isTrue);
  });

  testWidgets('FocusableItem calls onSelect on tap', (tester) async {
    var called = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusableItem(
            onSelect: () => called = true,
            child: const Text('Item'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Item'));
    await tester.pump();

    expect(called, isTrue);
  });
}
