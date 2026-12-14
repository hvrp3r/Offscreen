import 'package:flutter/foundation.dart';

/// An audio or subtitle track of a media.
@immutable
class PlayerTrack {
  const PlayerTrack(this.id, {this.title, this.language});

  /// Turns subtitles off.
  static const none = 'no';

  final String id;
  final String? title;
  final String? language;

  @override
  bool operator ==(Object other) =>
      other is PlayerTrack &&
      other.id == id &&
      other.title == title &&
      other.language == language;

  @override
  int get hashCode => Object.hash(id, title, language);
}

@immutable
class PlaybackState {
  const PlaybackState({
    this.playing = false,
    this.buffering = false,
    this.completed = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 100,
    this.error,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
    this.audioTrack,
    this.subtitleTrack,
  });

  final bool playing;
  final bool buffering;
  final bool completed;
  final Duration position;
  final Duration duration;

  /// Between 0 and 100.
  final double volume;

  final String? error;

  final List<PlayerTrack> audioTracks;
  final List<PlayerTrack> subtitleTracks;

  /// The id of the track heard, if known.
  final String? audioTrack;

  /// The id of the subtitles shown, or [PlayerTrack.none].
  final String? subtitleTrack;

  PlaybackState copyWith({
    bool? playing,
    bool? buffering,
    bool? completed,
    Duration? position,
    Duration? duration,
    double? volume,
    String? error,
    List<PlayerTrack>? audioTracks,
    List<PlayerTrack>? subtitleTracks,
    String? audioTrack,
    String? subtitleTrack,
  }) {
    return PlaybackState(
      playing: playing ?? this.playing,
      buffering: buffering ?? this.buffering,
      completed: completed ?? this.completed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      error: error ?? this.error,
      audioTracks: audioTracks ?? this.audioTracks,
      subtitleTracks: subtitleTracks ?? this.subtitleTracks,
      audioTrack: audioTrack ?? this.audioTrack,
      subtitleTrack: subtitleTrack ?? this.subtitleTrack,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PlaybackState &&
      other.playing == playing &&
      other.buffering == buffering &&
      other.completed == completed &&
      other.position == position &&
      other.duration == duration &&
      other.volume == volume &&
      other.error == error &&
      listEquals(other.audioTracks, audioTracks) &&
      listEquals(other.subtitleTracks, subtitleTracks) &&
      other.audioTrack == audioTrack &&
      other.subtitleTrack == subtitleTrack;

  @override
  int get hashCode => Object.hash(
    playing,
    buffering,
    completed,
    position,
    duration,
    volume,
    error,
    Object.hashAll(audioTracks),
    Object.hashAll(subtitleTracks),
    audioTrack,
    subtitleTrack,
  );
}
