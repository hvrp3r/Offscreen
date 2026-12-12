import 'package:flutter/widgets.dart';

import 'playback_state.dart';

abstract interface class OffscreenPlayer {
  PlaybackState get state;

  Stream<PlaybackState> get stateChanges;

  Future<void> open(Uri media, {Duration start = Duration.zero});

  Future<void> play();

  Future<void> pause();

  Future<void> playOrPause();

  Future<void> seek(Duration position);

  /// [volume] is between 0 and 100.
  Future<void> setVolume(double volume);

  Future<void> stop();

  Widget buildView(BuildContext context);

  Future<void> dispose();
}
