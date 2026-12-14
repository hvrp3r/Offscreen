import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_api_client.dart';
import 'fake_player.dart';

Finder _row(String title) =>
    find.descendant(of: find.byType(ListRow), matching: find.text(title));

Finder _card(String title) =>
    find.descendant(of: find.byType(MediaCard), matching: find.text(title));

bool _focused(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasPrimaryFocus;

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  late FakePlayer player;

  List<String> opened() => [
    for (final call in player.calls)
      if (call.startsWith('open ')) call.split('/').last,
  ];

  Future<void> end(WidgetTester tester) async {
    player
      ..emit(const PlaybackState())
      ..emit(const PlaybackState(completed: true));
    await tester.pumpAndSettle();
  }

  // The album page, reached from the home screen with the remote only.
  Future<void> openAlbum(WidgetTester tester) async {
    player = FakePlayer();
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          recent: [sampleRecent[2]],
          albumDetail: sampleAlbumDetail,
        ),
        playerFactory: () => player,
      ),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
  }

  testWidgets('an album lists its tracks', (tester) async {
    await openAlbum(tester);

    expect(find.text('Goldberg'), findsOneWidget);
    expect(find.text('Kimiko Ishizaka'), findsOneWidget);
    expect(_row('Aria'), findsOneWidget);
    expect(_row('Variatio 2'), findsOneWidget);
  });

  testWidgets('Play all plays the tracks one after the other', (tester) async {
    await openAlbum(tester);

    await _press(tester, LogicalKeyboardKey.enter);
    await end(tester);
    await end(tester);
    await end(tester);

    expect(opened(), ['501', '502', '503']);
  });

  testWidgets('a track starts the queue there', (tester) async {
    await openAlbum(tester);

    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focused(tester, _row('Variatio 1')), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(opened(), ['502']);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(player.disposed, isTrue);
    expect(_focused(tester, _row('Variatio 1')), isTrue);
  });

  testWidgets('the player is driven with the remote', (tester) async {
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    // Play is focused, next is on its right.
    await _press(tester, LogicalKeyboardKey.enter);
    expect(player.calls.last, 'playOrPause');
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(opened(), ['501', '502', '501']);
  });

  testWidgets('previous restarts a track that is well under way', (
    tester,
  ) async {
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    player.emit(const PlaybackState(position: Duration(seconds: 20)));

    await _press(tester, LogicalKeyboardKey.mediaTrackPrevious);

    expect(player.calls.last, 'seek 0');
    expect(opened(), ['501']);
  });

  testWidgets('the position is moved with the arrows on the bar', (
    tester,
  ) async {
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    player.emit(
      const PlaybackState(
        position: Duration(seconds: 30),
        duration: Duration(minutes: 3),
      ),
    );
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.arrowUp);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowLeft);

    expect(player.calls.skip(1), ['seek 40', 'seek 20']);
  });

  testWidgets('repeat loops the queue, then the track', (tester) async {
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    // Repeat is the last button.
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);

    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.bySemanticsLabel('Repeat all'), findsOneWidget);
    await end(tester);
    await end(tester);
    await end(tester);
    expect(opened(), ['501', '502', '503', '501']);

    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.bySemanticsLabel('Repeat one'), findsOneWidget);
    await end(tester);
    expect(opened().last, '501');
  });

  testWidgets('a track of the queue is chosen with the remote', (tester) async {
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focused(tester, _row('Variatio 1').last), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(opened(), ['501', '502']);
  });

  testWidgets('the buttons are named for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await openAlbum(tester);
    await _press(tester, LogicalKeyboardKey.enter);
    player.emit(const PlaybackState(playing: true));
    await tester.pumpAndSettle();

    for (final label in [
      'Shuffle',
      'Previous track',
      'Pause',
      'Next track',
      'Repeat off',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('the library leads to artists and to the other tracks', (
    tester,
  ) async {
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          looseTracks: [sampleTracks.first],
          artists: [
            {'id': 4, 'name': 'Josh Woodward'},
          ],
          artistDetail: {
            'id': 4,
            'name': 'Josh Woodward',
            'albums': [
              {'id': 1, 'title': 'Ashes', 'year': null},
            ],
            'tracks': sampleTracks,
          },
        ),
        playerFactory: FakePlayer.new,
      ),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);
    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();
    expect(_card('Other tracks'), findsOneWidget);

    await tester.tap(find.text('Artists'));
    await tester.pumpAndSettle();
    await tester.tap(_card('Josh Woodward'));
    await tester.pumpAndSettle();

    expect(_card('Ashes'), findsOneWidget);
    expect(_row('Variatio 1'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_card('Josh Woodward'), findsOneWidget);
  });

  group('queue', () {
    test('shuffling keeps the current track and every other one', () {
      final queue = PlayQueue([1, 2, 3, 4, 5], start: 2, random: Random(1));

      queue.toggleShuffle();

      expect(queue.current, 3);
      expect(queue.position, 0);
      expect(queue.ordered, unorderedEquals([1, 2, 3, 4, 5]));

      queue
        ..next()
        ..toggleShuffle();

      expect(queue.ordered, [1, 2, 3, 4, 5]);
      expect(queue.position, queue.current - 1);
    });

    test('ends after the last track unless it repeats', () {
      final queue = PlayQueue([1, 2], start: 1);

      expect(queue.advance(), isFalse);
      expect(queue.next(), isFalse);
      expect(queue.current, 2);

      queue.cycleRepeat();
      expect(queue.advance(), isTrue);
      expect(queue.current, 1);
      expect(queue.previous(), isTrue);
      expect(queue.current, 2);
    });

    test('repeating one track still allows skipping it', () {
      final queue = PlayQueue([1, 2])
        ..cycleRepeat()
        ..cycleRepeat();

      expect(queue.advance(), isTrue);
      expect(queue.current, 1);
      expect(queue.next(), isTrue);
      expect(queue.current, 2);
    });
  });
}
