import 'dart:async';
import 'dart:io';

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
  Directory? _certificates;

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
  Future<void> open(
    Uri media, {
    Duration start = Duration.zero,
    MediaAccess? access,
  }) async {
    _update(const PlaybackState());
    await _trust(access);
    await _player.open(
      Media(media.toString(), start: start, httpHeaders: access?.headers),
    );
  }

  /// Makes libmpv accept the certificate of [access] and no other.
  Future<void> _trust(MediaAccess? access) async {
    final platform = _player.platform;
    if (access == null || platform is! NativePlayer) return;

    // libmpv reads it from a file, in a directory that only this user can use.
    final directory = _certificates ??= await Directory.systemTemp.createTemp(
      'offscreen-',
    );
    final certificate = File('${directory.path}/server.pem');
    await certificate.writeAsString(access.certificate, flush: true);
    await platform.setProperty('tls-verify', 'yes');
    await platform.setProperty('tls-ca-file', certificate.path);
    await platform.setProperty(
      'stream-lavf-o',
      'verifyhost=${access.certificateName}',
    );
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
    try {
      await _certificates?.delete(recursive: true);
    } on FileSystemException {
      // The system clears temporary files anyway.
    }
  }
}
