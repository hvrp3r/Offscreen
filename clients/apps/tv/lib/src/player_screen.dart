import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.media, required this.player});

  static const seekStep = Duration(seconds: 10);

  final Uri media;
  final OffscreenPlayer player;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  OffscreenPlayer get _player => widget.player;

  @override
  void initState() {
    super.initState();
    unawaited(_player.open(widget.media));
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  void _seekBy(Duration offset) {
    final state = _player.state;
    var target = state.position + offset;
    if (target < Duration.zero) {
      target = Duration.zero;
    } else if (state.duration > Duration.zero && target > state.duration) {
      target = state.duration;
    }
    unawaited(_player.seek(target));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.mediaPlayPause)) {
      unawaited(_player.playOrPause());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _seekBy(PlayerScreen.seekStep);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _seekBy(-PlayerScreen.seekStep);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.escape ||
            key == LogicalKeyboardKey.goBack)) {
      unawaited(Navigator.of(context).maybePop());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            _player.buildView(context),
            StreamBuilder<PlaybackState>(
              stream: _player.stateChanges,
              initialData: _player.state,
              builder: (context, snapshot) {
                if (snapshot.data?.error == null) {
                  return const SizedBox.shrink();
                }
                return Center(
                  child: Text(
                    OffscreenLocalizations.of(context).playbackError,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
