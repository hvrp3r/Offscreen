import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/offscreen_player.dart';

void main() {
  test('copyWith changes only the given fields', () {
    const state = PlaybackState(position: Duration(seconds: 3), volume: 40);

    final next = state.copyWith(playing: true);

    expect(next.playing, isTrue);
    expect(next.position, const Duration(seconds: 3));
    expect(next.volume, 40);
  });

  test('states with the same values are equal', () {
    expect(
      const PlaybackState(duration: Duration(minutes: 2)),
      const PlaybackState().copyWith(duration: const Duration(minutes: 2)),
    );
  });
}
