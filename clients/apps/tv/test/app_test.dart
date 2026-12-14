import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_api_client.dart';

void main() {
  testWidgets('navigation rail shows every destination', (tester) async {
    await tester.pumpWidget(OffscreenTvApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Sources'), findsWidgets);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('first rail item has focus on launch', (tester) async {
    await tester.pumpWidget(OffscreenTvApp(apiClient: fakeApiClient()));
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
    await tester.pumpWidget(OffscreenTvApp(apiClient: fakeApiClient()));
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
}
