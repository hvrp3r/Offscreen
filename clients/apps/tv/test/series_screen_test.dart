import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_api_client.dart';
import 'fake_player.dart';

Finder _row(String title) =>
    find.descendant(of: find.byType(ListRow), matching: find.text(title));

bool _focused(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasPrimaryFocus;

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

const _ended = PlaybackState(completed: true);

void main() {
  late List<FakePlayer> players;

  String opened(FakePlayer player) => player.calls.first;

  // The series page, reached from the home screen with the remote only.
  Future<void> openSeries(WidgetTester tester) async {
    players = [];
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          recent: [sampleRecent[1]],
          seriesDetail: sampleSeriesDetail,
        ),
        playerFactory: () {
          final player = FakePlayer();
          players.add(player);
          return player;
        },
      ),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
  }

  testWidgets('lists the seasons and the episodes of the first one', (
    tester,
  ) async {
    await openSeries(tester);

    expect(find.text('Season 1'), findsOneWidget);
    expect(find.text('Season 2'), findsOneWidget);
    expect(find.text('Specials'), findsOneWidget);
    expect(_row('Llama Drama'), findsOneWidget);
    expect(_row('Gran Dillama'), findsOneWidget);
    expect(_focused(tester, _row('Llama Drama')), isTrue);
  });

  testWidgets('a season is chosen with the remote', (tester) async {
    await openSeries(tester);

    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(_row('Llama Drama'), findsNothing);
    expect(_row('Episode 1'), findsOneWidget);
  });

  testWidgets('an episode plays through the stream endpoint', (tester) async {
    await openSeries(tester);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(opened(players.single), endsWith('/api/v1/stream/101'));
    expect(find.text('Caminandes  ·  S1 E1  ·  Llama Drama'), findsOneWidget);
  });

  testWidgets('the next episode starts after a countdown', (tester) async {
    await openSeries(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    players.single.emit(_ended);
    await tester.pumpAndSettle();
    expect(find.text('Starts in 10 s'), findsOneWidget);
    await tester.pump(EpisodePlayerScreen.countdown);
    await tester.pumpAndSettle();

    expect(players, hasLength(2));
    expect(players.first.disposed, isTrue);
    expect(opened(players.last), endsWith('/api/v1/stream/102'));
    // The new player has the keyboard.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(players.last.calls.last, 'playOrPause');
  });

  testWidgets('the next episode can be started without waiting', (
    tester,
  ) async {
    await openSeries(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    players.single.emit(_ended);
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.enter);

    expect(opened(players.last), endsWith('/api/v1/stream/102'));
    expect(find.text('Play now'), findsNothing);
  });

  testWidgets('Back cancels the countdown, then leaves the player', (
    tester,
  ) async {
    await openSeries(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    players.single.emit(_ended);
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.escape);
    await tester.pump(EpisodePlayerScreen.countdown);

    expect(find.text('Play now'), findsNothing);
    expect(players, hasLength(1));
    expect(players.single.disposed, isFalse);

    await _press(tester, LogicalKeyboardKey.escape);

    expect(players.single.disposed, isTrue);
    expect(_focused(tester, _row('Llama Drama')), isTrue);
  });

  testWidgets('the Cancel button is reached with the arrows', (tester) async {
    await openSeries(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    players.single.emit(_ended);
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('Play now'), findsNothing);
    // The arrows did not reach the player under the countdown.
    expect(players.single.calls, hasLength(1));
  });

  testWidgets('the chaining crosses seasons and stops before the specials', (
    tester,
  ) async {
    await openSeries(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    for (final fileId in [102, 201]) {
      players.last.emit(_ended);
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.enter);
      expect(opened(players.last), endsWith('/api/v1/stream/$fileId'));
    }
    players.last.emit(_ended);
    await tester.pumpAndSettle();

    expect(find.text('Play now'), findsNothing);

    await _press(tester, LogicalKeyboardKey.escape);

    // Back on the season of the last episode watched.
    expect(_focused(tester, _row('Episode 1')), isTrue);
  });

  testWidgets('a series that cannot be fetched can be retried', (tester) async {
    await tester.pumpWidget(
      OffscreenTvApp(apiClient: fakeApiClient(recent: [sampleRecent[1]])),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowRight);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('This page could not be loaded.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Recently Added'), findsOneWidget);
  });
}
