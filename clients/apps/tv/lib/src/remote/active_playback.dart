import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_player/offscreen_player.dart';

/// A player on screen that a remote can drive.
abstract interface class PlaybackTarget {
  RendererState get remoteState;

  void handle(RendererCommand command);
}

/// What the remotes are told of a player in [state].
RendererState rendererStateOf(PlaybackState state, {String? title}) =>
    RendererState(
      status: switch (state) {
        // Played to the end despite an error on the way: the queue goes on.
        PlaybackState(completed: true, duration: > Duration.zero) =>
          PlaybackStatus.ended,
        PlaybackState(error: _?) => PlaybackStatus.error,
        PlaybackState(completed: true) => PlaybackStatus.ended,
        PlaybackState(buffering: true) => PlaybackStatus.buffering,
        PlaybackState(playing: true) => PlaybackStatus.playing,
        // Nothing is known of the media until it has opened.
        PlaybackState(duration: Duration.zero) => PlaybackStatus.buffering,
        _ => PlaybackStatus.paused,
      },
      title: title,
      position: state.position,
      duration: state.duration,
      volume: state.volume,
      audioTracks: _tracks(state.audioTracks),
      subtitleTracks: _tracks(state.subtitleTracks),
      audioTrack: state.audioTrack,
      subtitleTrack: state.subtitleTrack,
    );

List<MediaTrack> _tracks(List<PlayerTrack> tracks) => [
  for (final track in tracks)
    MediaTrack(track.id, title: track.title, language: track.language),
];

/// Leaves the player of [context], with anything it opened over itself.
void closePlayer(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null) return;
  Navigator.of(context)
    ..popUntil((other) => other == route)
    ..pop();
}

/// The player on screen, if any.
class ActivePlayback extends ChangeNotifier {
  PlaybackTarget? _target;

  PlaybackTarget? get target => _target;

  RendererState get state => _target?.remoteState ?? const RendererState();

  void attach(PlaybackTarget target) {
    _target = target;
    notifyListeners();
  }

  void detach(PlaybackTarget target) {
    if (_target != target) return;
    _target = null;
    notifyListeners();
  }

  /// Called by the target each time what it plays changes.
  void changed(PlaybackTarget target) {
    if (_target == target) notifyListeners();
  }
}
