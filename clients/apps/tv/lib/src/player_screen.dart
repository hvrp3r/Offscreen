import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'playback_scope.dart';
import 'remote/active_playback.dart';

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.media,
    required this.player,
    this.title,
    this.access,
  });

  static const seekStep = Duration(seconds: 10);
  static const controlsHideDelay = Duration(seconds: 3);
  static const volumeIndicatorDelay = Duration(milliseconds: 1500);
  static const volumeStep = 10.0;

  final Uri media;
  final OffscreenPlayer player;
  final String? title;

  /// Set to play from a server over the network.
  final MediaAccess? access;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> implements PlaybackTarget {
  OffscreenPlayer get _player => widget.player;

  bool _controlsVisible = true;
  bool _wasPlaying = false;
  bool _volumeIndicatorVisible = false;
  double _volumeBeforeMute = 100;
  Timer? _hideTimer;
  Timer? _volumeIndicatorTimer;
  StreamSubscription<PlaybackState>? _stateSubscription;
  ActivePlayback? _remote;

  @override
  void initState() {
    super.initState();
    unawaited(_player.open(widget.media, access: widget.access));
    _stateSubscription = _player.stateChanges.listen(_onStateChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_remote == null) {
      _remote = PlaybackScope.activeOf(context);
      _remote?.attach(this);
    }
  }

  @override
  void dispose() {
    _remote?.detach(this);
    _hideTimer?.cancel();
    _volumeIndicatorTimer?.cancel();
    unawaited(_stateSubscription?.cancel());
    unawaited(_player.dispose());
    super.dispose();
  }

  void _onStateChanged(PlaybackState state) {
    _remote?.changed(this);
    if (state.playing == _wasPlaying) {
      return;
    }
    _wasPlaying = state.playing;
    _revealControls(playing: state.playing);
  }

  void _revealControls({required bool playing}) {
    _hideTimer?.cancel();
    setState(() => _controlsVisible = true);
    if (playing) {
      _hideTimer = Timer(PlayerScreen.controlsHideDelay, () {
        setState(() => _controlsVisible = false);
      });
    }
  }

  void _toggleControls() {
    if (_controlsVisible) {
      _hideTimer?.cancel();
      setState(() => _controlsVisible = false);
    } else {
      _revealControls(playing: _player.state.playing);
    }
  }

  void _seekTo(Duration target) {
    final duration = _player.state.duration;
    var clamped = target;
    if (clamped < Duration.zero) {
      clamped = Duration.zero;
    } else if (duration > Duration.zero && clamped > duration) {
      clamped = duration;
    }
    unawaited(_player.seek(clamped));
  }

  void _seekBy(Duration offset) => _seekTo(_player.state.position + offset);

  void _togglePlayback() => unawaited(_player.playOrPause());

  void _changeVolume(double delta) => _setVolume(_player.state.volume + delta);

  void _setVolume(double volume) {
    final next = volume.clamp(0.0, 100.0).toDouble();
    if (next > 0) {
      _volumeBeforeMute = next;
    }
    unawaited(_player.setVolume(next));
    _flashVolumeIndicator();
  }

  void _flashVolumeIndicator() {
    _volumeIndicatorTimer?.cancel();
    setState(() => _volumeIndicatorVisible = true);
    _volumeIndicatorTimer = Timer(PlayerScreen.volumeIndicatorDelay, () {
      setState(() => _volumeIndicatorVisible = false);
    });
  }

  void _toggleMute() {
    final volume = _player.state.volume;
    if (volume > 0) {
      _volumeBeforeMute = volume;
      unawaited(_player.setVolume(0));
    } else {
      unawaited(_player.setVolume(_volumeBeforeMute));
    }
  }

  void _close() => unawaited(Navigator.of(context).maybePop());

  @override
  RendererState get remoteState {
    final state = _player.state;
    return RendererState(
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
      title: widget.title,
      position: state.position,
      duration: state.duration,
      volume: state.volume,
      audioTracks: _tracks(state.audioTracks),
      subtitleTracks: _tracks(state.subtitleTracks),
      audioTrack: state.audioTrack,
      subtitleTrack: state.subtitleTrack,
    );
  }

  static List<MediaTrack> _tracks(List<PlayerTrack> tracks) => [
    for (final track in tracks)
      MediaTrack(track.id, title: track.title, language: track.language),
  ];

  @override
  void handle(RendererCommand command) {
    switch (command) {
      case PlayCommand():
        unawaited(_player.play());
      case PauseCommand():
        unawaited(_player.pause());
      case PlayPauseCommand():
        _togglePlayback();
      case StopCommand():
        final route = ModalRoute.of(context);
        if (route == null) return;
        Navigator.of(context)
          ..popUntil((other) => other == route)
          ..pop();
        return;
      case SeekCommand(:final position):
        _seekTo(position);
      case SeekByCommand(:final offset):
        _seekBy(offset);
      case VolumeCommand(:final volume):
        _setVolume(volume);
      case VolumeByCommand(:final delta):
        _changeVolume(delta);
      case AudioTrackCommand(:final trackId):
        unawaited(_player.setAudioTrack(trackId));
      case SubtitleTrackCommand(:final trackId):
        unawaited(_player.setSubtitleTrack(trackId));
      // Not about this player.
      case NavigateCommand() || OpenCommand() || NextCommand():
        return;
    }
    _revealControls(playing: _player.state.playing);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    _revealControls(playing: _player.state.playing);
    final key = event.logicalKey;
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.space ||
            key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.select ||
            key == LogicalKeyboardKey.mediaPlayPause)) {
      _togglePlayback();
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
    if (key == LogicalKeyboardKey.audioVolumeUp) {
      _changeVolume(PlayerScreen.volumeStep);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.audioVolumeDown) {
      _changeVolume(-PlayerScreen.volumeStep);
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.escape ||
            key == LogicalKeyboardKey.goBack)) {
      _close();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _keepAlive(PlaybackState state, Widget bar) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _revealControls(playing: state.playing),
      child: bar,
    );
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
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleControls,
              child: _player.buildView(context),
            ),
            StreamBuilder<PlaybackState>(
              stream: _player.stateChanges,
              initialData: _player.state,
              builder: (context, snapshot) {
                final state = snapshot.data ?? _player.state;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (state.error != null)
                      Center(
                        child: Text(
                          OffscreenLocalizations.of(context).playbackError,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 48),
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            key: const ValueKey('volume-indicator'),
                            opacity: _volumeIndicatorVisible ? 1 : 0,
                            duration: const Duration(milliseconds: 300),
                            child: _VolumeIndicator(volume: state.volume),
                          ),
                        ),
                      ),
                    ),
                    AnimatedOpacity(
                      key: const ValueKey('controls'),
                      opacity: _controlsVisible ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: IgnorePointer(
                        ignoring: !_controlsVisible,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Align(
                              alignment: Alignment.topCenter,
                              child: _keepAlive(
                                state,
                                _TopBar(title: widget.title, onBack: _close),
                              ),
                            ),
                            Align(
                              alignment: Alignment.bottomCenter,
                              child: _keepAlive(
                                state,
                                _BottomBar(
                                  state: state,
                                  onSeek: _seekTo,
                                  onSeekBy: _seekBy,
                                  onTogglePlayback: _togglePlayback,
                                  onToggleMute: _toggleMute,
                                  onChangeVolume: _changeVolume,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onBack});

  final String? title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return _ScrimBar(
      alignment: Alignment.topCenter,
      padding: const EdgeInsets.fromLTRB(32, 24, 48, 48),
      child: Row(
        children: [
          _ControlButton(
            icon: Icons.arrow_back_rounded,
            size: 40,
            onTap: onBack,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.state,
    required this.onSeek,
    required this.onSeekBy,
    required this.onTogglePlayback,
    required this.onToggleMute,
    required this.onChangeVolume,
  });

  final PlaybackState state;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onSeekBy;
  final VoidCallback onTogglePlayback;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onChangeVolume;

  @override
  Widget build(BuildContext context) {
    final time =
        '${formatPlaybackTime(state.position)} / '
        '${formatPlaybackTime(state.duration)}';
    final duration = state.duration;

    return _ScrimBar(
      alignment: Alignment.bottomCenter,
      padding: const EdgeInsets.fromLTRB(48, 48, 48, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Slider(
            key: const ValueKey('seek-bar'),
            value: duration > Duration.zero
                ? state.position.inMilliseconds / duration.inMilliseconds
                : 0,
            onChanged: (fraction) => onSeek(duration * fraction),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    time,
                    style: const TextStyle(color: Colors.white, fontSize: 20),
                  ),
                ),
              ),
              _ControlButton(
                icon: Icons.replay_10_rounded,
                onTap: () => onSeekBy(-PlayerScreen.seekStep),
              ),
              _ControlButton(
                icon: state.playing
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 56,
                onTap: onTogglePlayback,
              ),
              _ControlButton(
                icon: Icons.forward_10_rounded,
                onTap: () => onSeekBy(PlayerScreen.seekStep),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ControlButton(
                        icon: state.volume > 0
                            ? Icons.volume_up_rounded
                            : Icons.volume_off_rounded,
                        onTap: onToggleMute,
                      ),
                      _ControlButton(
                        icon: Icons.remove_rounded,
                        onTap: () => onChangeVolume(-PlayerScreen.volumeStep),
                      ),
                      _ControlButton(
                        icon: Icons.add_rounded,
                        onTap: () => onChangeVolume(PlayerScreen.volumeStep),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VolumeIndicator extends StatelessWidget {
  const _VolumeIndicator({required this.volume});

  /// Between 0 and 100.
  final double volume;

  static const _width = 64.0;
  static const _barWidth = 4.0;
  static const _barHeight = 160.0;
  static const _radius = BorderRadius.all(Radius.circular(2));

  @override
  Widget build(BuildContext context) {
    final fraction = (volume / 100).clamp(0.0, 1.0);

    return SizedBox(
      width: _width,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: _barWidth,
            height: _barHeight,
            child: Stack(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(70),
                    borderRadius: _radius,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(120),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: fraction,
                    widthFactor: 1,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: _radius,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${volume.round()}%',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              shadows: [Shadow(blurRadius: 6, color: Colors.black54)],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScrimBar extends StatelessWidget {
  const _ScrimBar({
    required this.alignment,
    required this.padding,
    required this.child,
  });

  final Alignment alignment;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fadeFromTop = alignment == Alignment.topCenter;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: fadeFromTop ? Alignment.topCenter : Alignment.bottomCenter,
          end: fadeFromTop ? Alignment.bottomCenter : Alignment.topCenter,
          colors: [Colors.black.withAlpha(200), Colors.transparent],
        ),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.onTap,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    return InkResponse(
      onTap: onTap,
      radius: size,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(icon, color: Colors.white, size: size),
      ),
    );
  }
}

class _Slider extends StatefulWidget {
  const _Slider({super.key, required this.value, required this.onChanged});

  /// Between 0 and 1.
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_Slider> createState() => _SliderState();
}

class _SliderState extends State<_Slider> {
  double? _dragValue;

  static double _fractionAt(double dx, double width) {
    if (width <= 0) {
      return 0;
    }
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final shown = (_dragValue ?? widget.value).clamp(0.0, 1.0);

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) =>
              widget.onChanged(_fractionAt(details.localPosition.dx, width)),
          onHorizontalDragStart: (details) => setState(
            () => _dragValue = _fractionAt(details.localPosition.dx, width),
          ),
          onHorizontalDragUpdate: (details) => setState(
            () => _dragValue = _fractionAt(details.localPosition.dx, width),
          ),
          onHorizontalDragEnd: (_) {
            final value = _dragValue;
            setState(() => _dragValue = null);
            if (value != null) {
              widget.onChanged(value);
            }
          },
          onHorizontalDragCancel: () => setState(() => _dragValue = null),
          child: SizedBox(
            height: 28,
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(60),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: shown,
                  alignment: Alignment.centerLeft,
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: offscreenPurple,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment(shown * 2 - 1, 0),
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
