import 'package:flutter/widgets.dart';
import 'package:offscreen_player/offscreen_player.dart';

import 'remote/active_playback.dart';

class PlaybackScope extends InheritedWidget {
  const PlaybackScope({
    required this.playerFactory,
    required super.child,
    this.active,
    super.key,
  });

  final OffscreenPlayer Function()? playerFactory;

  /// Where the player on screen is made known to remotes.
  final ActivePlayback? active;

  static OffscreenPlayer Function() playerFactoryOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PlaybackScope>();
    return scope?.playerFactory ?? MediaKitPlayer.new;
  }

  static ActivePlayback? activeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlaybackScope>()?.active;

  @override
  bool updateShouldNotify(PlaybackScope oldWidget) =>
      playerFactory != oldWidget.playerFactory || active != oldWidget.active;
}
