import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_api_client.dart';

bool _focused(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasPrimaryFocus;

Finder _card(String title) =>
    find.descendant(of: find.byType(MediaCard), matching: find.text(title));

bool _railFocused(WidgetTester tester) => [
  'Home',
  'Library',
  'Sources',
  'Settings',
].any((label) => _focused(tester, find.text(label)));

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(
    OffscreenTvApp(
      apiClient: fakeApiClient(
        recent: [sampleRecent.first],
        movies: sampleMovies,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('arrows move between the rail and the Home cards', (
    tester,
  ) async {
    await _pumpApp(tester);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, _card('Big Buck Bunny')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, _card('Big Buck Bunny')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_railFocused(tester), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, _card('Big Buck Bunny')), isTrue);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(_focused(tester, find.text('Home')), isTrue);
  });

  testWidgets('arrows move between the rail, the movies and the categories', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, _card('Big Buck Bunny')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, _card('Sintel')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focused(tester, find.text('Library')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focused(tester, find.text('Movies')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, find.text('Music')), isTrue);

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focused(tester, find.text('Series')), isTrue);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(_focused(tester, find.text('Library')), isTrue);
  });

  testWidgets('arrow left from the last category stays in the categories', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    Focus.of(tester.element(find.text('Music'))).requestFocus();
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focused(tester, find.text('Series')), isTrue);
  });

  testWidgets('arrows stay on the rail when a section has nothing to focus', (
    tester,
  ) async {
    await _pumpApp(tester);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, find.text('Settings')), isTrue);
  });
}
