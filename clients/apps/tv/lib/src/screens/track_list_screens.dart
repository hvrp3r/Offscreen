import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../music/music_player_screen.dart';
import '../widgets/detail_page.dart';
import '../widgets/list_row.dart';
import '../widgets/media_card.dart';

class AlbumScreen extends StatelessWidget {
  const AlbumScreen({
    required this.apiClient,
    required this.albumId,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final int albumId;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    int albumId,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AlbumScreen(apiClient: apiClient, albumId: albumId),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DetailPage<AlbumDetail>(
      load: () => apiClient.getAlbum(albumId),
      builder: (context, album) => _TrackList(
        apiClient: apiClient,
        title: album.title,
        details: [?album.artist, ?album.year?.toString()],
        tracks: album.tracks,
        numberOf: (index) => album.tracks[index].trackNumber,
        // Only when it is not the artist of the album.
        subtitleOf: (track) =>
            track.artist == album.artist ? null : track.artist,
      ),
    );
  }
}

class ArtistScreen extends StatelessWidget {
  const ArtistScreen({
    required this.apiClient,
    required this.artistId,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final int artistId;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    int artistId,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ArtistScreen(apiClient: apiClient, artistId: artistId),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return DetailPage<ArtistDetail>(
      load: () => apiClient.getArtist(artistId),
      builder: (context, artist) => _TrackList(
        apiClient: apiClient,
        title: artist.name,
        albums: artist.albums,
        tracksHeading: l10n.tracksHeading,
        tracks: artist.tracks,
        subtitleOf: (track) => track.album,
      ),
    );
  }
}

/// The tracks of no album.
class LooseTracksScreen extends StatelessWidget {
  const LooseTracksScreen({required this.apiClient, super.key});

  final OffscreenApiClient apiClient;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => LooseTracksScreen(apiClient: apiClient),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return DetailPage<List<Track>>(
      load: apiClient.getLooseTracks,
      builder: (context, tracks) => _TrackList(
        apiClient: apiClient,
        title: l10n.looseTracks,
        tracks: tracks,
        subtitleOf: (track) => track.artist,
      ),
    );
  }
}

class _TrackList extends StatelessWidget {
  const _TrackList({
    required this.apiClient,
    required this.title,
    required this.tracks,
    required this.subtitleOf,
    this.details = const [],
    this.albums = const [],
    this.tracksHeading,
    this.numberOf,
  });

  final OffscreenApiClient apiClient;
  final String title;
  final List<Track> tracks;
  final String? Function(Track track) subtitleOf;
  final List<String> details;
  final List<ArtistAlbum> albums;
  final String? tracksHeading;

  /// Without it, tracks are numbered by their place in the list.
  final int? Function(int index)? numberOf;

  void _play(BuildContext context, {int? start, bool shuffled = false}) {
    unawaited(
      MusicPlayerScreen.open(
        context,
        apiClient,
        tracks,
        start: start,
        shuffled: shuffled,
      ),
    );
  }

  List<Widget> _header(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context).textTheme;

    return [
      Semantics(
        header: true,
        child: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.headlineLarge,
        ),
      ),
      if (details.isNotEmpty)
        Text(
          details.join('  ·  '),
          style: TextStyle(color: Colors.white.withAlpha(180), fontSize: 18),
        ),
      if (tracks.isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              TvButton(
                label: l10n.playAll,
                icon: Icons.play_arrow_rounded,
                autofocus: true,
                onSelect: () => _play(context),
              ),
              TvButton(
                label: l10n.shuffle,
                icon: Icons.shuffle_rounded,
                onSelect: () => _play(context, shuffled: true),
              ),
            ],
          ),
        ),
      if (albums.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: SizedBox(
            height: 160,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(8),
              itemCount: albums.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, index) => MediaCard(
                title: albums[index].title,
                subtitle: albums[index].year?.toString(),
                kind: 'album',
                width: 144,
                onSelect: () =>
                    AlbumScreen.open(context, apiClient, albums[index].id),
              ),
            ),
          ),
        ),
      if (tracksHeading case final heading?)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            header: true,
            child: Text(heading, style: theme.titleLarge),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      itemCount: tracks.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _header(context),
          );
        }
        final track = tracks[index - 1];
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: ListRow(
            key: ValueKey('track-${track.id}'),
            title: track.title,
            subtitle: subtitleOf(track),
            number: numberOf == null ? index : numberOf!(index - 1),
            onSelect: () => _play(context, start: index - 1),
          ),
        );
      },
    );
  }
}
