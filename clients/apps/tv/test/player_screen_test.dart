import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_tv/main.dart';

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
}
