import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:offscreen_player/offscreen_player.dart';

class FakePlayer implements OffscreenPlayer {
  final calls = <String>[];
  final _states = StreamController<PlaybackState>.broadcast(sync: true);
  PlaybackState _state = const PlaybackState();
  bool disposed = false;

  void emit(PlaybackState next) {
    _state = next;
    _states.add(next);
  }

  /// Reports [earlier] when the player is already at [latest], as a real one
  /// does when both change at once.
  void emitLate(PlaybackState earlier, PlaybackState latest) {
    _state = latest;
    _states.add(earlier);
    _states.add(latest);
  }

  @override
  PlaybackState get state => _state;

  @override
  Stream<PlaybackState> get stateChanges => _states.stream;

  MediaAccess? access;

  @override
  Future<void> open(
    Uri media, {
    Duration start = Duration.zero,
    MediaAccess? access,
  }) async {
    this.access = access;
    calls.add('open $media');
    _state = PlaybackState(volume: _state.volume);
  }

  @override
  Future<void> play() async => calls.add('play');

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> playOrPause() async => calls.add('playOrPause');

  @override
  Future<void> seek(Duration position) async =>
      calls.add('seek ${position.inSeconds}');

  @override
  Future<void> setVolume(double volume) async => calls.add('volume $volume');

  @override
  Future<void> setAudioTrack(String id) async => calls.add('audio $id');

  @override
  Future<void> setSubtitleTrack(String id) async => calls.add('subtitle $id');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Widget buildView(BuildContext context) => const SizedBox.expand();

  @override
  Future<void> dispose() async {
    disposed = true;
    await _states.close();
  }
}
