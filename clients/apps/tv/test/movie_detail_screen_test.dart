import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_tv/main.dart';
import 'package:offscreen_tv/src/player_screen.dart';
import 'package:offscreen_tv/src/playback_scope.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'fake_api_client.dart';
import 'fake_player.dart';

const _streamUrl = 'http://localhost:9090/api/v1/stream/7';

Widget _detail({
  required FakePlayer player,
  Map<String, dynamic>? movieDetail = sampleMovieDetail,
}) {
  return MaterialApp(
    theme: offscreenDarkTheme(),
    localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
    supportedLocales: OffscreenLocalizations.supportedLocales,
    home: PlaybackScope(
      playerFactory: () => player,
      child: MovieDetailScreen(
        apiClient: fakeApiClient(movieDetail: movieDetail),
        movieId: 1,
      ),
    ),
  );
}

bool _playHasFocus(WidgetTester tester) =>
    Focus.of(tester.element(find.text('Play'))).hasPrimaryFocus;

Future<void> _openDetailFromHome(WidgetTester tester) async {
  await tester.pumpWidget(
    OffscreenTvApp(
      apiClient: fakeApiClient(
        recent: sampleRecent,
        movieDetail: sampleMovieDetail,
      ),
      playerFactory: () => FakePlayer(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byType(MediaCard).first);
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows title, year, runtime and play button', (tester) async {
    await tester.pumpWidget(_detail(player: FakePlayer()));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('2008  ·  10 min'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
  });

  testWidgets('enter on play opens the player with the stream URL', (
    tester,
  ) async {
    final player = FakePlayer();
    await tester.pumpWidget(_detail(player: player));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(player.calls, ['open $_streamUrl']);
    expect(find.byType(PlayerScreen), findsOneWidget);
  });

  testWidgets('leaving the player focuses play, then back leaves', (
    tester,
  ) async {
    await _openDetailFromHome(tester);

    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.escape);

    expect(find.byType(PlayerScreen), findsNothing);
    expect(_playHasFocus(tester), isTrue);

    await _press(tester, LogicalKeyboardKey.escape);

    expect(find.text('2008  ·  10 min'), findsNothing);
  });

  testWidgets('leaving the player focuses play when focus was lost', (
    tester,
  ) async {
    await _openDetailFromHome(tester);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Play'));
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.escape);

    expect(_playHasFocus(tester), isTrue);
  });

  testWidgets('arrows cannot take focus away from play', (tester) async {
    await _openDetailFromHome(tester);

    for (final key in [
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
    ]) {
      await _press(tester, key);
      expect(_playHasFocus(tester), isTrue, reason: key.keyLabel);
    }
  });

  testWidgets('escape leaves a movie that has no file', (tester) async {
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          recent: sampleRecent,
          movieDetail: {...sampleMovieDetail, 'fileId': null},
        ),
        playerFactory: () => FakePlayer(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(MediaCard).first);
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.escape);

    expect(find.text('2008  ·  10 min'), findsNothing);
  });

  testWidgets('escape returns from the detail screen', (tester) async {
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          movies: sampleMovies,
          movieDetail: sampleMovieDetail,
        ),
        playerFactory: () => FakePlayer(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big Buck Bunny'));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('2008  ·  10 min'), findsNothing);
    expect(find.text('Big Buck Bunny'), findsOneWidget);
  });

  testWidgets('hides play when the movie has no file', (tester) async {
    await tester.pumpWidget(
      _detail(
        player: FakePlayer(),
        movieDetail: {...sampleMovieDetail, 'fileId': null},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('Play'), findsNothing);
  });

  testWidgets('shows an error when the movie cannot be loaded', (tester) async {
    await tester.pumpWidget(_detail(player: FakePlayer(), movieDetail: null));
    await tester.pumpAndSettle();

    expect(find.text('This movie could not be loaded.'), findsOneWidget);
  });

  testWidgets('selecting a movie in the library opens its detail', (
    tester,
  ) async {
    final player = FakePlayer();
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          movies: sampleMovies,
          movieDetail: sampleMovieDetail,
        ),
        playerFactory: () => player,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big Buck Bunny'));
    await tester.pumpAndSettle();

    expect(find.text('2008  ·  10 min'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(player.calls, ['open $_streamUrl']);
  });

  testWidgets('selecting a recent movie on home opens its detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          recent: sampleRecent,
          movieDetail: sampleMovieDetail,
        ),
        playerFactory: () => FakePlayer(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(MediaCard).first);
    await tester.pumpAndSettle();

    expect(find.text('2008  ·  10 min'), findsOneWidget);
  });
}
