import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import '../remote/remote_actions.dart';
import '../remote/remote_controller.dart';

/// The choice of the audio and subtitle tracks of what plays.
class TrackButtons extends StatelessWidget {
  const TrackButtons({required this.remote, required this.state, super.key});

  final RemoteController remote;
  final RendererState state;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        if (state.audioTracks.length > 1)
          OutlinedButton.icon(
            icon: const Icon(Icons.audiotrack_rounded),
            label: Text(l10n.remoteAudio),
            onPressed: () => _choose(
              context,
              title: l10n.remoteAudio,
              tracks: state.audioTracks,
              chosen: state.audioTrack,
              command: AudioTrackCommand.new,
            ),
          ),
        if (state.subtitleTracks.isNotEmpty)
          OutlinedButton.icon(
            icon: const Icon(Icons.subtitles_rounded),
            label: Text(l10n.remoteSubtitles),
            onPressed: () => _choose(
              context,
              title: l10n.remoteSubtitles,
              tracks: state.subtitleTracks,
              chosen: state.subtitleTrack,
              command: SubtitleTrackCommand.new,
              off: l10n.remoteSubtitlesOff,
            ),
          ),
      ],
    );
  }

  Future<void> _choose(
    BuildContext context, {
    required String title,
    required List<MediaTrack> tracks,
    required String? chosen,
    required RendererCommand Function(String trackId) command,
    String? off,
  }) async {
    final l10n = OffscreenLocalizations.of(context);
    final choices = [
      if (off != null) (MediaTrack.none, off),
      for (final (index, track) in tracks.indexed)
        (track.id, _name(l10n, track, index)),
    ];

    final id = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final (id, name) in choices)
              ListTile(
                title: Text(name),
                selected: id == chosen,
                trailing: id == chosen ? const Icon(Icons.check_rounded) : null,
                onTap: () => Navigator.of(context).pop(id),
              ),
          ],
        ),
      ),
    );
    if (id == null || !context.mounted) return;
    unawaited(pressRemote(context, remote, command(id)));
  }

  static String _name(
    OffscreenLocalizations l10n,
    MediaTrack track,
    int index,
  ) {
    final parts = [track.title, track.language].nonNulls;
    return parts.isEmpty ? l10n.remoteTrack(index + 1) : parts.join(' · ');
  }
}
