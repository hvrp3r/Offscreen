import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_tv/main.dart';

void main() {
  testWidgets('shows the welcome message in English', (tester) async {
    await tester.pumpWidget(const OffscreenTvApp());

    expect(find.text('Your media center is ready.'), findsOneWidget);
  });

  testWidgets('shows the welcome message in French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(const OffscreenTvApp());
    await tester.pumpAndSettle();

    expect(find.text('Votre media center est prêt.'), findsOneWidget);
  });

  testWidgets('navigation rail shows three destinations', (tester) async {
    await tester.pumpWidget(const OffscreenTvApp());

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('first rail item has focus on launch', (tester) async {
    await tester.pumpWidget(const OffscreenTvApp());
    await tester.pumpAndSettle();

    final focusNodes = <FocusNode>[];
    tester.element(find.text('Home')).visitAncestorElements((element) {
      if (element.widget is Focus) {
        final focus = element.widget as Focus;
        if (focus.focusNode != null) {
          focusNodes.add(focus.focusNode!);
        }
      }
      return true;
    });

    expect(focusNodes.any((n) => n.hasFocus), isTrue);
  });

  testWidgets('arrow down moves focus to next rail item', (tester) async {
    await tester.pumpWidget(const OffscreenTvApp());
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    final focusNodes = <FocusNode>[];
    tester.element(find.text('Library')).visitAncestorElements((element) {
      if (element.widget is Focus) {
        final focus = element.widget as Focus;
        if (focus.focusNode != null) {
          focusNodes.add(focus.focusNode!);
        }
      }
      return true;
    });

    expect(focusNodes.any((n) => n.hasFocus || n.hasPrimaryFocus), isTrue);
  });

  testWidgets('enter key selects rail item and switches screen', (
    tester,
  ) async {
    await tester.pumpWidget(const OffscreenTvApp());
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.video_library), findsWidgets);
  });
}
