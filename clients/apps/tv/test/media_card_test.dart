import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_tv/main.dart';

void main() {
  testWidgets('displays title and subtitle', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCard(
            title: 'Big Buck Bunny',
            subtitle: '2008',
            kind: 'movie',
            onSelect: () {},
          ),
        ),
      ),
    );

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('2008'), findsOneWidget);
  });

  testWidgets('calls onSelect on enter key', (tester) async {
    var selected = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCard(
            title: 'Test',
            kind: 'movie',
            autofocus: true,
            onSelect: () => selected = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(selected, isTrue);
  });

  testWidgets('calls onSelect on tap', (tester) async {
    var selected = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCard(
            title: 'Test',
            kind: 'movie',
            onSelect: () => selected = true,
          ),
        ),
      ),
    );

    await tester.tap(find.text('Test'));
    expect(selected, isTrue);
  });

  testWidgets('hides subtitle when null', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCard(title: 'No Year', kind: 'movie', onSelect: () {}),
        ),
      ),
    );

    expect(find.text('No Year'), findsOneWidget);
  });

  testWidgets('album card uses square aspect ratio', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MediaCard(
            title: 'Album',
            kind: 'album',
            width: 150,
            onSelect: () {},
          ),
        ),
      ),
    );

    final sizedBox = tester.widget<SizedBox>(
      find.descendant(
        of: find.byType(MediaCard),
        matching: find.byType(SizedBox).first,
      ),
    );
    expect(sizedBox.width, 150);
    expect(sizedBox.height, 150);
  });
}
