import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../remote/remote_actions.dart';
import '../remote/remote_controller.dart';
import '../widgets/queue_section.dart';
import '../widgets/track_buttons.dart';

const _skip = Duration(seconds: 10);
const _volumeStep = 10.0;

class RemoteScreen extends StatelessWidget {
  const RemoteScreen({required this.remote, super.key});

  final RemoteController remote;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListenableBuilder(
        listenable: remote,
        builder: (context, _) {
          final renderer = remote.renderer;
          return renderer == null
              ? const _NoPlayer()
              : _Controls(remote: remote, renderer: renderer);
        },
      ),
    );
  }
}

class _NoPlayer extends StatelessWidget {
  const _NoPlayer();

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.settings_remote_rounded,
              size: 64,
              color: offscreenPurple.withAlpha(120),
            ),
            const SizedBox(height: 16),
            Text(l10n.remoteNotConnected, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              l10n.remoteHint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.remote, required this.renderer});

  final RemoteController remote;
  final Renderer renderer;

  void _press(BuildContext context, RendererCommand command) =>
      unawaited(pressRemote(context, remote, command));

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);
    final state = renderer.state;
    final loaded = state.status != PlaybackStatus.idle;
    final playing =
        state.status == PlaybackStatus.playing ||
        state.status == PlaybackStatus.buffering;
    final status = switch (state.status) {
      PlaybackStatus.idle => l10n.remoteNothingPlaying,
      PlaybackStatus.playing => l10n.remotePlaying,
      PlaybackStatus.paused => l10n.remotePaused,
      PlaybackStatus.buffering => l10n.remoteBuffering,
      PlaybackStatus.ended => l10n.remoteEnded,
      PlaybackStatus.error => l10n.playbackError,
    };

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _PlayerName(remote: remote, renderer: renderer),
        const SizedBox(height: 8),
        if (state.title case final title?)
          Text(
            title,
            style: theme.textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
        Semantics(
          liveRegion: true,
          child: Text(status, textAlign: TextAlign.center),
        ),
        const SizedBox(height: 8),
        _Progress(
          state: state,
          onSeek: (position) => _press(context, SeekCommand(position)),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            IconButton(
              iconSize: 32,
              tooltip: l10n.remoteRewind,
              icon: const Icon(Icons.replay_10_rounded),
              onPressed: loaded
                  ? () => _press(context, SeekByCommand(-_skip))
                  : null,
            ),
            IconButton.filled(
              iconSize: 48,
              tooltip: playing ? l10n.remotePause : l10n.remotePlay,
              icon: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: loaded
                  ? () => _press(context, const PlayPauseCommand())
                  : null,
            ),
            IconButton(
              iconSize: 32,
              tooltip: l10n.remoteForward,
              icon: const Icon(Icons.forward_10_rounded),
              onPressed: loaded
                  ? () => _press(context, const SeekByCommand(_skip))
                  : null,
            ),
            IconButton(
              iconSize: 32,
              tooltip: l10n.remoteStop,
              icon: const Icon(Icons.stop_rounded),
              onPressed: loaded
                  ? () => _press(context, const StopCommand())
                  : null,
            ),
          ],
        ),
        _Volume(
          volume: state.volume,
          enabled: loaded,
          onCommand: (command) => _press(context, command),
        ),
        if (loaded) TrackButtons(remote: remote, state: state),
        const SizedBox(height: 16),
        _DirectionalPad(onKey: (key) => _press(context, NavigateCommand(key))),
        if (renderer.queue.isNotEmpty)
          QueueSection(remote: remote, queue: renderer.queue),
      ],
    );
  }
}

class _PlayerName extends StatelessWidget {
  const _PlayerName({required this.remote, required this.renderer});

  final RemoteController remote;
  final Renderer renderer;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    if (remote.renderers.length < 2) {
      return Text(
        renderer.name,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleMedium,
      );
    }
    return DropdownButtonFormField<String>(
      // Built again when the chosen player changes from elsewhere.
      key: ValueKey(renderer.id),
      initialValue: renderer.id,
      isExpanded: true,
      itemHeight: null,
      decoration: InputDecoration(labelText: l10n.remotePlayer),
      items: [
        for (final other in remote.renderers)
          DropdownMenuItem(value: other.id, child: Text(other.name)),
      ],
      onChanged: (id) {
        if (id != null) remote.select(id);
      },
    );
  }
}

/// A slider that keeps the value chosen until the player reports another one.
class _RemoteSlider extends StatefulWidget {
  const _RemoteSlider({
    required this.value,
    required this.max,
    required this.label,
    required this.describe,
    required this.onChosen,
  });

  final double value;
  final double max;
  final String label;
  final String Function(double value) describe;

  /// Null when there is nothing to set.
  final ValueChanged<double>? onChosen;

  @override
  State<_RemoteSlider> createState() => _RemoteSliderState();
}

class _RemoteSliderState extends State<_RemoteSlider> {
  double? _held;
  bool _dragging = false;

  @override
  void didUpdateWidget(_RemoteSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.value != widget.value) _held = null;
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onChosen != null && widget.max > 0;
    // Kept while disabled, so that the volume is not shown as another one.
    final max = widget.max > 0 ? widget.max : 1.0;
    final value = (_held ?? widget.value).clamp(0.0, max);

    return MergeSemantics(
      child: Semantics(
        label: widget.label,
        child: Slider(
          value: value,
          max: max,
          semanticFormatterCallback: widget.describe,
          onChangeStart: enabled ? (_) => _dragging = true : null,
          onChanged: enabled ? (next) => setState(() => _held = next) : null,
          onChangeEnd: enabled
              ? (next) {
                  _dragging = false;
                  widget.onChosen!(next);
                }
              : null,
        ),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.state, required this.onSeek});

  final RendererState state;
  final ValueChanged<Duration> onSeek;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    String time(double milliseconds) =>
        formatPlaybackTime(Duration(milliseconds: milliseconds.round()));
    final position = formatPlaybackTime(state.position);
    final duration = formatPlaybackTime(state.duration);

    return Column(
      children: [
        _RemoteSlider(
          value: state.position.inMilliseconds.toDouble(),
          max: state.duration.inMilliseconds.toDouble(),
          label: l10n.remotePosition,
          describe: time,
          onChosen: state.duration > Duration.zero
              ? (value) => onSeek(Duration(milliseconds: value.round()))
              : null,
        ),
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            children: [Text(position), Text(duration)],
          ),
        ),
      ],
    );
  }
}

class _Volume extends StatelessWidget {
  const _Volume({
    required this.volume,
    required this.enabled,
    required this.onCommand,
  });

  final double volume;
  final bool enabled;
  final ValueChanged<RendererCommand> onCommand;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Row(
      children: [
        IconButton(
          tooltip: l10n.remoteVolumeDown,
          icon: const Icon(Icons.volume_down_rounded),
          onPressed: enabled
              ? () => onCommand(const VolumeByCommand(-_volumeStep))
              : null,
        ),
        Expanded(
          child: _RemoteSlider(
            value: volume,
            max: 100,
            label: l10n.remoteVolume,
            describe: (value) => '${value.round()}%',
            onChosen: enabled
                ? (value) => onCommand(VolumeCommand(value.roundToDouble()))
                : null,
          ),
        ),
        IconButton(
          tooltip: l10n.remoteVolumeUp,
          icon: const Icon(Icons.volume_up_rounded),
          onPressed: enabled
              ? () => onCommand(const VolumeByCommand(_volumeStep))
              : null,
        ),
      ],
    );
  }
}

class _DirectionalPad extends StatelessWidget {
  const _DirectionalPad({required this.onKey});

  final ValueChanged<NavigationKey> onKey;

  static const _size = 72.0;

  Widget _arrow(NavigationKey key, IconData icon, String label) =>
      IconButton.filledTonal(
        iconSize: 36,
        style: IconButton.styleFrom(minimumSize: const Size.square(_size)),
        tooltip: label,
        icon: Icon(icon),
        onPressed: () => onKey(key),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    const gap = SizedBox.square(dimension: 8);

    return Column(
      children: [
        _arrow(
          NavigationKey.up,
          Icons.keyboard_arrow_up_rounded,
          l10n.remoteUp,
        ),
        gap,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _arrow(
              NavigationKey.left,
              Icons.keyboard_arrow_left_rounded,
              l10n.remoteLeft,
            ),
            gap,
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.square(_size),
                shape: const CircleBorder(),
              ),
              onPressed: () => onKey(NavigationKey.select),
              child: Text(l10n.remoteOk),
            ),
            gap,
            _arrow(
              NavigationKey.right,
              Icons.keyboard_arrow_right_rounded,
              l10n.remoteRight,
            ),
          ],
        ),
        gap,
        _arrow(
          NavigationKey.down,
          Icons.keyboard_arrow_down_rounded,
          l10n.remoteDown,
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(144, 56)),
          onPressed: () => onKey(NavigationKey.back),
          icon: const Icon(Icons.arrow_back_rounded),
          label: Text(l10n.remoteBack),
        ),
      ],
    );
  }
}
