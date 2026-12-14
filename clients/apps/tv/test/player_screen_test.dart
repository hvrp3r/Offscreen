import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_tv/main.dart';
import 'package:offscreen_tv/src/player_screen.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'fake_player.dart';

void main() {
  final media = Uri.parse('https://example.org/movie.mkv');

  Future<FakePlayer> startPlayer(WidgetTester tester) async {
    final player = FakePlayer();
    await tester.pumpWidget(
      OffscreenTvApp(initialMedia: media, playerFactory: () => player),
    );
    await tester.pumpAndSettle();
    return player;
  }

  testWidgets('opens the media given at launch', (tester) async {
    final player = await startPlayer(tester);

    expect(player.calls, ['open $media']);
  });

  testWidgets('Enter and Space toggle playback', (tester) async {
    final player = await startPlayer(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);

    expect(player.calls.skip(1), ['playOrPause', 'playOrPause']);
  });

  testWidgets('arrows seek by ten seconds within the media', (tester) async {
    final player = await startPlayer(tester);
    player.emit(
      const PlaybackState(
        position: Duration(seconds: 5),
        duration: Duration(seconds: 12),
      ),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);

    expect(player.calls.skip(1), ['seek 12', 'seek 0']);
  });

  testWidgets('Escape returns to the welcome screen and releases the player', (
    tester,
  ) async {
    final player = await startPlayer(tester);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('Your media center is ready.'), findsOneWidget);
    expect(player.disposed, isTrue);
  });

  testWidgets('shows a translated message when playback fails', (tester) async {
    final player = await startPlayer(tester);

    player.emit(const PlaybackState(error: 'Failed to open'));
    await tester.pump();

    expect(find.text('This media cannot be played.'), findsOneWidget);
  });

  group('controls overlay', () {
    double controlsOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(find.byKey(const ValueKey('controls')))
        .opacity;

    testWidgets('shows position and duration', (tester) async {
      final player = await startPlayer(tester);
      player.emit(
        const PlaybackState(
          position: Duration(seconds: 5),
          duration: Duration(seconds: 12),
        ),
      );
      await tester.pump();

      expect(find.text('00:05 / 00:12'), findsOneWidget);
    });

    testWidgets('hides while playing after the delay', (tester) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(playing: true));
      await tester.pump();
      expect(controlsOpacity(tester), 1);

      await tester.pump(PlayerScreen.controlsHideDelay);

      expect(controlsOpacity(tester), 0);
    });

    testWidgets('stays visible while paused', (tester) async {
      await startPlayer(tester);

      await tester.pump(PlayerScreen.controlsHideDelay * 2);

      expect(controlsOpacity(tester), 1);
    });

    testWidgets('a key press brings the controls back', (tester) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(playing: true));
      await tester.pump(PlayerScreen.controlsHideDelay);
      expect(controlsOpacity(tester), 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();

      expect(controlsOpacity(tester), 1);
      await tester.pump(PlayerScreen.controlsHideDelay);
    });
  });

  group('pointer controls', () {
    testWidgets('tapping play toggles playback', (tester) async {
      final player = await startPlayer(tester);

      await tester.tap(find.byIcon(Icons.play_arrow_rounded));
      await tester.pump();

      expect(player.calls.last, 'playOrPause');
    });

    testWidgets('tapping replay seeks back ten seconds', (tester) async {
      final player = await startPlayer(tester);
      player.emit(
        const PlaybackState(
          position: Duration(seconds: 30),
          duration: Duration(minutes: 2),
        ),
      );
      await tester.pump();

      await tester.tap(find.byIcon(Icons.replay_10_rounded));
      await tester.pump();

      expect(player.calls.last, 'seek 20');
    });

    testWidgets('tapping the seek bar seeks to that point', (tester) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(duration: Duration(seconds: 12)));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey('seek-bar')));
      await tester.pump();

      expect(player.calls.last, 'seek 6');
    });

    testWidgets('dragging the seek bar seeks where it is released', (
      tester,
    ) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(duration: Duration(seconds: 12)));
      await tester.pump();
      final bar = find.byKey(const ValueKey('seek-bar'));
      final width = tester.getSize(bar).width;

      await tester.drag(bar, Offset(width * 0.25, 0));
      await tester.pump();

      expect(player.calls.last, 'seek 9');
    });

    testWidgets('mute button silences then restores the volume', (
      tester,
    ) async {
      final player = await startPlayer(tester);

      await tester.tap(find.byIcon(Icons.volume_up_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 0.0');

      player.emit(const PlaybackState(volume: 0));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.volume_off_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 100.0');
    });

    testWidgets('plus and minus buttons step the volume by ten', (
      tester,
    ) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(volume: 50));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 60.0');

      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 40.0');
    });

    testWidgets('volume never leaves the zero to hundred range', (
      tester,
    ) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(volume: 95));
      await tester.pump();

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 100.0');

      player.emit(const PlaybackState(volume: 5));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(player.calls.last, 'volume 0.0');
    });

    testWidgets('remote volume keys step the volume', (tester) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(volume: 50));
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeUp);
      await tester.pump();
      expect(player.calls.last, 'volume 60.0');

      await tester.sendKeyEvent(LogicalKeyboardKey.audioVolumeDown);
      await tester.pump();
      expect(player.calls.last, 'volume 40.0');
    });

    testWidgets('volume indicator fades in on change and out after a delay', (
      tester,
    ) async {
      final player = await startPlayer(tester);
      player.emit(const PlaybackState(volume: 50));
      await tester.pump();
      final indicator = find.byKey(const ValueKey('volume-indicator'));
      double opacity() => tester.widget<AnimatedOpacity>(indicator).opacity;
      expect(opacity(), 0);

      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(opacity(), 1);
      expect(find.text('50%'), findsOneWidget);

      await tester.pump(PlayerScreen.volumeIndicatorDelay);
      expect(opacity(), 0);
    });

    testWidgets('tapping the video toggles the controls', (tester) async {
      await startPlayer(tester);
      final opacity = find.byKey(const ValueKey('controls'));

      await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<AnimatedOpacity>(opacity).opacity, 0);

      await tester.tapAt(tester.getCenter(find.byType(Scaffold)));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<AnimatedOpacity>(opacity).opacity, 1);
    });

    testWidgets('shows the title and a back button', (tester) async {
      final player = FakePlayer();
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerScreen(
            media: media,
            player: player,
            title: 'Big Buck Bunny',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Big Buck Bunny'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    });
  });

  test('formats times under and over an hour', () {
    expect(formatPlaybackTime(const Duration(seconds: 65)), '01:05');
    expect(formatPlaybackTime(const Duration(seconds: 3725)), '1:02:05');
    expect(formatPlaybackTime(const Duration(seconds: -3)), '00:00');
  });
}
