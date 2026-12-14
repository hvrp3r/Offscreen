import 'package:flutter/widgets.dart';

import 'playback_state.dart';

/// How to read a media from a server with a self-signed certificate.
class MediaAccess {
  const MediaAccess({
    required this.headers,
    required this.certificate,
    required this.certificateName,
  });

  /// Sent with each request, to identify this device.
  final Map<String, String> headers;

  /// The only certificate to trust, in PEM.
  final String certificate;

  /// The name the certificate is verified against, whatever the address.
  final String certificateName;
}

abstract interface class OffscreenPlayer {
  PlaybackState get state;

  Stream<PlaybackState> get stateChanges;

  Future<void> open(
    Uri media, {
    Duration start = Duration.zero,
    MediaAccess? access,
  });

  Future<void> play();

  Future<void> pause();

  Future<void> playOrPause();

  Future<void> seek(Duration position);

  /// [volume] is between 0 and 100.
  Future<void> setVolume(double volume);

  /// [id] is one of [PlaybackState.audioTracks].
  Future<void> setAudioTrack(String id);

  /// [id] is one of [PlaybackState.subtitleTracks], or [PlayerTrack.none].
  Future<void> setSubtitleTrack(String id);

  Future<void> stop();

  Widget buildView(BuildContext context);

  Future<void> dispose();
}
