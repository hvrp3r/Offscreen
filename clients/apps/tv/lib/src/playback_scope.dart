import 'package:flutter/widgets.dart';
import 'package:offscreen_player/offscreen_player.dart';

class PlaybackScope extends InheritedWidget {
  const PlaybackScope({
    required this.playerFactory,
    required super.child,
    super.key,
  });

  final OffscreenPlayer Function()? playerFactory;

  static OffscreenPlayer Function() playerFactoryOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PlaybackScope>();
    return scope?.playerFactory ?? MediaKitPlayer.new;
  }

  @override
  bool updateShouldNotify(PlaybackScope oldWidget) =>
      playerFactory != oldWidget.playerFactory;
}
