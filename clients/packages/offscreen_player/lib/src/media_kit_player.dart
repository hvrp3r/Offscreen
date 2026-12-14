import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'certificate_authorities.dart';
import 'offscreen_player.dart';
import 'playback_state.dart';

class MediaKitPlayer implements OffscreenPlayer {
  MediaKitPlayer({this.authorities}) : _player = Player() {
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
      streams.tracks.listen(_onTracks),
      streams.track.listen((_) => unawaited(_readSelection())),
    ]);
  }

  /// Must be called once before the first player is created.
  static void ensureInitialized() => MediaKit.ensureInitialized();

  /// Trusted in place of the authorities of the system.
  @visibleForTesting
  final File? authorities;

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

  // media_kit lists the automatic choice and the absence of one among the
  // tracks: neither is a track of the media.
  static bool _isTrack(String id) => id != 'auto' && id != PlayerTrack.none;

  void _onTracks(Tracks tracks) {
    _update(
      _state.copyWith(
        audioTracks: [
          for (final track in tracks.audio)
            if (_isTrack(track.id))
              PlayerTrack(
                track.id,
                title: track.title,
                language: track.language,
              ),
        ],
        subtitleTracks: [
          for (final track in tracks.subtitle)
            if (_isTrack(track.id))
              PlayerTrack(
                track.id,
                title: track.title,
                language: track.language,
              ),
        ],
      ),
    );
    unawaited(_readSelection());
  }

  // The selection of media_kit stays "auto" until one is made: libmpv knows
  // which tracks it chose.
  Future<void> _readSelection() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    final String audio;
    final String subtitle;
    try {
      audio = await platform.getProperty('current-tracks/audio/id');
      subtitle = await platform.getProperty('current-tracks/sub/id');
    } on Object {
      return;
    }
    if (_states.isClosed) return;
    _update(
      _state.copyWith(
        audioTrack: audio,
        subtitleTrack: subtitle.isEmpty ? PlayerTrack.none : subtitle,
      ),
    );
  }

  @override
  Future<void> open(
    Uri media, {
    Duration start = Duration.zero,
    MediaAccess? access,
  }) async {
    // The volume belongs to the player, not to the media.
    _update(PlaybackState(volume: _state.volume));
    // Mbed TLS checks no name for an IP address: any trusted certificate passes.
    if (access == null &&
        media.isScheme('https') &&
        InternetAddress.tryParse(media.host) != null) {
      await _player.stop();
      _update(_state.copyWith(error: 'Cannot verify ${media.host}'));
      return;
    }
    await _prepareConnection(access);
    await _player.open(
      Media(media.toString(), start: start, httpHeaders: access?.headers),
    );
  }

  /// Makes libmpv verify the server, against the certificate of [access] and no
  /// other, or else against the authorities of the system.
  Future<void> _prepareConnection(MediaAccess? access) async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;

    // libmpv reads files, in a directory that only this user can use.
    final directory = _certificates ??= await Directory.systemTemp.createTemp(
      'offscreen-',
    );
    final trusted = access == null
        ? authorities ?? await systemAuthorities(directory)
        : await File('${directory.path}/server.pem')
              .writeAsString(access.certificate, flush: true);
    // media_kit keeps the headers of the previous media, the device token among
    // them, for one that has none.
    await platform.setProperty('http-header-fields', '');
    await platform.setProperty('tls-verify', 'yes');
    await platform.setProperty('tls-ca-file', trusted?.path ?? '');
    await platform.setProperty(
      'stream-lavf-o',
      access == null ? '' : 'verifyhost=${access.certificateName}',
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
  Future<void> setAudioTrack(String id) async {
    final track = _player.state.tracks.audio.where((t) => t.id == id);
    if (track.isNotEmpty) await _player.setAudioTrack(track.first);
  }

  @override
  Future<void> setSubtitleTrack(String id) async {
    final track = _player.state.tracks.subtitle.where((t) => t.id == id);
    if (track.isNotEmpty) await _player.setSubtitleTrack(track.first);
  }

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
