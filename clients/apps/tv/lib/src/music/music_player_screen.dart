import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../media_access.dart';
import '../playback_scope.dart';
import '../player_screen.dart';
import '../remote/active_playback.dart';
import '../widgets/list_row.dart';
import 'play_queue.dart';

/// Plays a queue of tracks, until it is left.
class MusicPlayerScreen extends StatefulWidget {
  const MusicPlayerScreen({
    required this.apiClient,
    required this.queue,
    required this.player,
    super.key,
  });

  /// Past it, "previous" restarts the track.
  static const restartThreshold = Duration(seconds: 3);

  final OffscreenApiClient apiClient;
  final PlayQueue<Track> queue;
  final OffscreenPlayer player;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    List<Track> tracks, {
    int? start,
    bool shuffled = false,
  }) {
    final player = PlaybackScope.playerFactoryOf(context)();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MusicPlayerScreen(
          apiClient: apiClient,
          queue: PlayQueue(tracks, start: start, shuffled: shuffled),
          player: player,
        ),
      ),
    );
  }

  @override
  State<MusicPlayerScreen> createState() => _MusicPlayerScreenState();
}

class _MusicPlayerScreenState extends State<MusicPlayerScreen>
    implements PlaybackTarget {
  static const _rowExtent = 72.0;

  OffscreenPlayer get _player => widget.player;
  PlayQueue<Track> get _queue => widget.queue;

  final _queueScroll = ScrollController();
  final _queueFocus = FocusNode(canRequestFocus: false, skipTraversal: true);
  StreamSubscription<PlaybackState>? _states;
  bool _completed = false;
  ActivePlayback? _remote;

  @override
  void initState() {
    super.initState();
    _states = _player.stateChanges.listen(_onState);
    _open();
    _showCurrentLater();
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
    unawaited(_states?.cancel());
    unawaited(_player.dispose());
    _queueScroll.dispose();
    _queueFocus.dispose();
    super.dispose();
  }

  void _open() {
    _completed = false;
    unawaited(
      _player.open(
        widget.apiClient.streamUrl(_queue.current.fileId),
        access: mediaAccessOf(widget.apiClient),
      ),
    );
  }

  // Events arrive late: only the player knows where it is now. An older one
  // would tell the remotes of an end before the queue has moved on.
  void _onState(PlaybackState _) {
    final completed = _player.state.completed;
    final ended = completed && !_completed;
    _completed = completed;
    // Between two tracks of this queue nothing has ended: the core would start
    // what a remote queued over the next one.
    if (ended && _queue.advance()) {
      _change();
    } else {
      _remote?.changed(this);
    }
  }

  @override
  RendererState get remoteState =>
      rendererStateOf(_player.state, title: _queue.current.title);

  @override
  void handle(RendererCommand command) {
    switch (command) {
      case PlayCommand():
        if (_player.state.completed) {
          _change();
        } else {
          unawaited(_player.play());
        }
      case PauseCommand():
        unawaited(_player.pause());
      case PlayPauseCommand():
        _togglePlayback();
      case StopCommand():
        closePlayer(context);
      case SeekCommand(:final position):
        _seekTo(position);
      case SeekByCommand(:final offset):
        _seekTo(_player.state.position + offset);
      case VolumeCommand(:final volume):
        unawaited(_player.setVolume(volume.clamp(0.0, 100.0)));
      case VolumeByCommand(:final delta):
        _changeVolume(delta);
      // Not about this player.
      case AudioTrackCommand() ||
          SubtitleTrackCommand() ||
          NavigateCommand() ||
          OpenCommand() ||
          NextCommand():
        return;
    }
  }

  /// Plays the track the queue now points at.
  void _change() {
    setState(_open);
    _showCurrentLater();
  }

  void _showCurrentLater() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Someone browsing the queue is left where they are.
      if (!mounted || !_queueScroll.hasClients || _queueFocus.hasFocus) return;
      _queueScroll.jumpTo(
        (_queue.position * _rowExtent).clamp(
          0,
          _queueScroll.position.maxScrollExtent,
        ),
      );
    });
  }

  void _togglePlayback() {
    if (_player.state.completed) {
      _change();
    } else {
      unawaited(_player.playOrPause());
    }
  }

  void _next() {
    if (_queue.next()) _change();
  }

  void _previous() {
    if (_player.state.position <= MusicPlayerScreen.restartThreshold &&
        _queue.previous()) {
      _change();
    } else {
      unawaited(_player.seek(Duration.zero));
    }
  }

  void _toggleShuffle() {
    setState(_queue.toggleShuffle);
    _showCurrentLater();
  }

  void _seekTo(Duration target) {
    final duration = _player.state.duration;
    var clamped = target < Duration.zero ? Duration.zero : target;
    if (duration > Duration.zero && clamped > duration) clamped = duration;
    unawaited(_player.seek(clamped));
  }

  void _changeVolume(double delta) {
    final volume = (_player.state.volume + delta).clamp(0.0, 100.0).toDouble();
    unawaited(_player.setVolume(volume));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.audioVolumeUp) {
      _changeVolume(PlayerScreen.volumeStep);
    } else if (key == LogicalKeyboardKey.audioVolumeDown) {
      _changeVolume(-PlayerScreen.volumeStep);
    } else if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    } else if (key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      _togglePlayback();
    } else if (key == LogicalKeyboardKey.mediaTrackNext) {
      _next();
    } else if (key == LogicalKeyboardKey.mediaTrackPrevious) {
      _previous();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return TvBackScope(
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(40),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _buildNowPlaying(context)),
                const SizedBox(width: 40),
                Expanded(flex: 2, child: _buildQueue(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNowPlaying(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);
    final track = _queue.current;
    final details = [?track.artist, ?track.album];

    return StreamBuilder<PlaybackState>(
      stream: _player.stateChanges,
      initialData: _player.state,
      builder: (context, snapshot) {
        final state = snapshot.data ?? _player.state;
        final playing = state.playing && !state.completed;
        final failed = state.error != null;

        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.all(Radius.circular(12)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: gradientForKind('album'),
                    ),
                  ),
                  child: Icon(
                    iconForKind('album'),
                    size: 72,
                    color: Colors.white.withAlpha(60),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Semantics(
              liveRegion: true,
              child: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              failed ? l10n.playbackError : details.join('  ·  '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: failed
                    ? theme.colorScheme.error
                    : Colors.white.withAlpha(170),
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            _SeekBar(
              position: state.position,
              duration: state.duration,
              onSeek: _seekTo,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _MusicButton(
                  icon: Icons.shuffle_rounded,
                  label: l10n.shuffle,
                  toggled: _queue.shuffled,
                  onSelect: _toggleShuffle,
                ),
                _MusicButton(
                  icon: Icons.skip_previous_rounded,
                  label: l10n.musicPrevious,
                  onSelect: _previous,
                ),
                _MusicButton(
                  icon: playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  label: playing ? l10n.musicPause : l10n.musicPlay,
                  autofocus: true,
                  size: 48,
                  onSelect: _togglePlayback,
                ),
                _MusicButton(
                  icon: Icons.skip_next_rounded,
                  label: l10n.musicNext,
                  onSelect: _next,
                ),
                _MusicButton(
                  icon: _queue.repeat == QueueRepeat.one
                      ? Icons.repeat_one_rounded
                      : Icons.repeat_rounded,
                  label: switch (_queue.repeat) {
                    QueueRepeat.off => l10n.repeatOff,
                    QueueRepeat.all => l10n.repeatAll,
                    QueueRepeat.one => l10n.repeatOne,
                  },
                  active: _queue.repeat != QueueRepeat.off,
                  onSelect: () => setState(_queue.cycleRepeat),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildQueue(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final tracks = _queue.ordered;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.queueHeading,
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: Focus(
            focusNode: _queueFocus,
            child: FocusTraversalGroup(
              child: ListView.builder(
                controller: _queueScroll,
                // Room for the focus ring of a scaled row.
                padding: const EdgeInsets.symmetric(horizontal: 10),
                itemExtent: _rowExtent,
                itemCount: tracks.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: ListRow(
                    key: ValueKey('queue-${tracks[index].id}'),
                    title: tracks[index].title,
                    subtitle: tracks[index].artist,
                    number: index + 1,
                    icon: index == _queue.position
                        ? Icons.equalizer_rounded
                        : null,
                    selected: index == _queue.position,
                    onSelect: () {
                      _queue.jumpTo(index);
                      _change();
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  bool _focused = false;

  Duration get _forward => widget.position + PlayerScreen.seekStep;
  Duration get _backward => widget.position - PlayerScreen.seekStep;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final target = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowRight => _forward,
      LogicalKeyboardKey.arrowLeft => _backward,
      _ => null,
    };
    if (target == null || event is KeyUpEvent) return KeyEventResult.ignored;
    widget.onSeek(target);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.duration;
    final time = formatPlaybackTime(widget.position);
    final total = formatPlaybackTime(duration);

    return Focus(
      onFocusChange: (focused) => setState(() => _focused = focused),
      onKeyEvent: _onKey,
      child: Semantics(
        slider: true,
        label: OffscreenLocalizations.of(context).playbackPosition,
        value: '$time / $total',
        increasedValue: formatPlaybackTime(_forward),
        decreasedValue: formatPlaybackTime(_backward),
        onIncrease: () => widget.onSeek(_forward),
        onDecrease: () => widget.onSeek(_backward),
        child: FocusRing(
          focused: _focused,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  Text(time),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LinearProgressIndicator(
                      value: duration > Duration.zero
                          ? widget.position.inMilliseconds /
                                duration.inMilliseconds
                          : 0,
                      minHeight: 6,
                      color: offscreenPurple,
                      backgroundColor: Colors.white.withAlpha(60),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(total),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicButton extends StatelessWidget {
  const _MusicButton({
    required this.icon,
    required this.label,
    required this.onSelect,
    this.autofocus = false,
    this.toggled,
    this.active = false,
    this.size = 32,
  });

  final IconData icon;
  final String label;
  final VoidCallback onSelect;
  final bool autofocus;

  /// Set for a button that is on or off.
  final bool? toggled;

  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          label: label,
          toggled: toggled,
          child: FocusableItem(
            autofocus: autofocus,
            onSelect: onSelect,
            borderRadius: const BorderRadius.all(Radius.circular(40)),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(
                icon,
                size: size,
                color: active || (toggled ?? false)
                    ? offscreenPurple
                    : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
