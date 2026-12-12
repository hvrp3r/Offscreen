import 'package:flutter/foundation.dart';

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
  });

  final bool playing;
  final bool buffering;
  final bool completed;
  final Duration position;
  final Duration duration;

  /// Between 0 and 100.
  final double volume;

  final String? error;

  PlaybackState copyWith({
    bool? playing,
    bool? buffering,
    bool? completed,
    Duration? position,
    Duration? duration,
    double? volume,
    String? error,
  }) {
    return PlaybackState(
      playing: playing ?? this.playing,
      buffering: buffering ?? this.buffering,
      completed: completed ?? this.completed,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      error: error ?? this.error,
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
      other.error == error;

  @override
  int get hashCode => Object.hash(
    playing,
    buffering,
    completed,
    position,
    duration,
    volume,
    error,
  );
}
