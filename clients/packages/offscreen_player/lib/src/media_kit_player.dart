import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'offscreen_player.dart';
import 'playback_state.dart';

class MediaKitPlayer implements OffscreenPlayer {
  MediaKitPlayer() : _player = Player() {
    _controller = VideoController(
      _player,
      configuration: const VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );
    final streams = _player.stream;
    _subscriptions.addAll([
      streams.playing.listen((v) => _update(_state.copyWith(playing: v))),
      streams.buffering.listen((v) => _update(_state.copyWith(buffering: v))),
      streams.completed.listen((v) => _update(_state.copyWith(completed: v))),
      streams.position.listen((v) => _update(_state.copyWith(position: v))),
      streams.duration.listen((v) => _update(_state.copyWith(duration: v))),
      streams.volume.listen((v) => _update(_state.copyWith(volume: v))),
      streams.error.listen((v) => _update(_state.copyWith(error: v))),
    ]);
  }

  /// Must be called once before the first player is created.
  static void ensureInitialized() => MediaKit.ensureInitialized();

  final Player _player;
  late final VideoController _controller;
  final _states = StreamController<PlaybackState>.broadcast();
  final _subscriptions = <StreamSubscription<Object?>>[];
  PlaybackState _state = const PlaybackState();

  @override
  PlaybackState get state => _state;

  @override
  Stream<PlaybackState> get stateChanges => _states.stream;

  void _update(PlaybackState next) {
    if (next == _state) {
      return;
    }
    _state = next;
    _states.add(next);
  }

  @override
  Future<void> open(Uri media, {Duration start = Duration.zero}) {
    _update(const PlaybackState());
    return _player.open(Media(media.toString(), start: start));
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> playOrPause() => _player.playOrPause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> stop() => _player.stop();

  @override
  Widget buildView(BuildContext context) => Video(
    controller: _controller,
    controls: (_) => const SizedBox.shrink(),
    fill: Colors.black,
  );

  @override
  Future<void> dispose() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _states.close();
    await _player.dispose();
  }
}
