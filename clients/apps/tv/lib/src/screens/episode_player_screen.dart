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

typedef _Entry = ({int season, Episode episode});

/// The player of an episode, which offers the next one at its end.
class EpisodePlayerScreen extends StatefulWidget {
  const EpisodePlayerScreen({
    required this.apiClient,
    required this.series,
    required this.episode,
    required this.playerFactory,
    this.onPlaying,
    super.key,
  });

  static const countdown = Duration(seconds: 10);

  final OffscreenApiClient apiClient;
  final SeriesDetail series;

  /// The first one played.
  final Episode episode;

  final OffscreenPlayer Function() playerFactory;
  final ValueChanged<Episode>? onPlaying;

  static Future<void> open(
    BuildContext context, {
    required OffscreenApiClient apiClient,
    required SeriesDetail series,
    required Episode episode,
    ValueChanged<Episode>? onPlaying,
  }) {
    final playerFactory = PlaybackScope.playerFactoryOf(context);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EpisodePlayerScreen(
          apiClient: apiClient,
          series: series,
          episode: episode,
          playerFactory: playerFactory,
          onPlaying: onPlaying,
        ),
      ),
    );
  }

  @override
  State<EpisodePlayerScreen> createState() => _EpisodePlayerScreenState();
}

class _EpisodePlayerScreenState extends State<EpisodePlayerScreen> {
  late final List<_Entry> _episodes = [
    for (final season in widget.series.seasons)
      for (final episode in season.episodes)
        (season: season.number, episode: episode),
  ];
  late int _index;
  late OffscreenPlayer _player;
  StreamSubscription<PlaybackState>? _states;
  bool _completed = false;
  bool _offered = false;

  @override
  void initState() {
    super.initState();
    _start(_episodes.indexWhere((e) => e.episode.id == widget.episode.id));
  }

  @override
  void dispose() {
    unawaited(_states?.cancel());
    super.dispose();
  }

  // The player screen disposes of the player it is given.
  void _start(int index) {
    unawaited(_states?.cancel());
    _index = index;
    _completed = false;
    _offered = false;
    _player = widget.playerFactory();
    _states = _player.stateChanges.listen(_onState);
    widget.onPlaying?.call(_episodes[index].episode);
  }

  void _onState(PlaybackState state) {
    if (state.completed == _completed) return;
    _completed = state.completed;
    setState(() => _offered = state.completed && _next != null);
  }

  /// The specials are not chained with the regular seasons.
  _Entry? get _next {
    if (_index + 1 >= _episodes.length) return null;
    final next = _episodes[_index + 1];
    final sameSeason = next.season == _episodes[_index].season;
    return sameSeason || next.season > 0 ? next : null;
  }

  String _title(OffscreenLocalizations l10n, _Entry entry) => [
    widget.series.title,
    l10n.episodeCode(entry.season, entry.episode.number),
    ?entry.episode.title,
  ].join('  ·  ');

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final entry = _episodes[_index];

    return Stack(
      fit: StackFit.expand,
      children: [
        PlayerScreen(
          key: ValueKey(entry.episode.id),
          media: widget.apiClient.streamUrl(entry.episode.fileId),
          player: _player,
          title: _title(l10n, entry),
          access: mediaAccessOf(widget.apiClient),
        ),
        if (_next case final next? when _offered)
          _NextEpisodeCountdown(
            title: _title(l10n, next),
            onPlay: () => setState(() => _start(_index + 1)),
            onCancel: () => setState(() => _offered = false),
          ),
      ],
    );
  }
}

class _NextEpisodeCountdown extends StatefulWidget {
  const _NextEpisodeCountdown({
    required this.title,
    required this.onPlay,
    required this.onCancel,
  });

  final String title;
  final VoidCallback onPlay;
  final VoidCallback onCancel;

  @override
  State<_NextEpisodeCountdown> createState() => _NextEpisodeCountdownState();
}

class _NextEpisodeCountdownState extends State<_NextEpisodeCountdown> {
  final _play = FocusNode(debugLabel: 'next-episode-play');
  final _cancel = FocusNode(debugLabel: 'next-episode-cancel');
  late final Timer _timer;
  int _seconds = EpisodePlayerScreen.countdown.inSeconds;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_seconds > 1) {
        setState(() => _seconds--);
      } else {
        timer.cancel();
        widget.onPlay();
      }
    });
    // The player holds the focus, so autofocus would not take it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _play.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _play.dispose();
    _cancel.dispose();
    super.dispose();
  }

  // Keeps the arrows between the two buttons.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    final back =
        key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.goBack ||
        key == LogicalKeyboardKey.browserBack;
    final arrow =
        key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown;
    if (!back && !arrow) return KeyEventResult.ignored;
    if (event is KeyDownEvent) {
      if (back) widget.onCancel();
      if (key == LogicalKeyboardKey.arrowLeft) _play.requestFocus();
      if (key == LogicalKeyboardKey.arrowRight) _cancel.requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    // The system Back cancels too, instead of leaving the player.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onCancel();
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _onKey,
        child: Material(
          color: Colors.black.withAlpha(120),
          child: Align(
            alignment: Alignment.bottomRight,
            // Clear of the controls of the player, shown once it stops.
            child: Container(
              margin: const EdgeInsets.fromLTRB(48, 48, 48, 160),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: const BorderRadius.all(Radius.circular(12)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      l10n.nextEpisode(widget.title),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(l10n.nextEpisodeIn(_seconds)),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TvButton(
                        label: l10n.nextEpisodePlay,
                        icon: Icons.skip_next_rounded,
                        focusNode: _play,
                        onSelect: widget.onPlay,
                      ),
                      const SizedBox(width: 14),
                      TvButton(
                        label: l10n.sourceCancel,
                        focusNode: _cancel,
                        onSelect: widget.onCancel,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
