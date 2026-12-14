import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'package:offscreen_api/offscreen_api.dart';

import '../widgets/connection_error.dart';
import '../widgets/media_card.dart';
import 'movie_detail_screen.dart';
import 'series_screen.dart';
import 'track_list_screens.dart';

enum LibraryCategory { movies, series, music, artists }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({required this.apiClient, this.refresh = 0, super.key});

  final OffscreenApiClient apiClient;

  /// Changing it fetches the library again, keeping what is shown meanwhile.
  final int refresh;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryCategory _category = LibraryCategory.movies;
  late Future<List<MovieSummary>> _moviesFuture;
  late Future<List<SeriesSummary>> _seriesFuture;
  late Future<(List<AlbumSummary>, List<Track>)> _musicFuture;
  late Future<List<ArtistSummary>> _artistsFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(LibraryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refresh != oldWidget.refresh) _load();
  }

  void _load() {
    // Only the shown category is listened to, so the others must not report
    // their errors as unhandled.
    _moviesFuture = widget.apiClient.getMovies()..ignore();
    _seriesFuture = widget.apiClient.getSeries()..ignore();
    _musicFuture = (
      widget.apiClient.getAlbums(),
      widget.apiClient.getLooseTracks(),
    ).wait..ignore();
    _artistsFuture = widget.apiClient.getArtists()..ignore();
  }

  String _kindForCategory() => switch (_category) {
    LibraryCategory.movies => 'movie',
    LibraryCategory.series => 'series',
    LibraryCategory.music => 'album',
    LibraryCategory.artists => 'artist',
  };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 28, 40, 20),
          child: _CategoryBar(
            selected: _category,
            onChanged: (c) => setState(() => _category = c),
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _buildContent(),
          ),
        ),
      ],
    );
  }

  Widget _buildContent() {
    return switch (_category) {
      LibraryCategory.movies => _MovieGrid(
        key: const ValueKey('movies'),
        future: _moviesFuture,
        kind: _kindForCategory(),
        apiClient: widget.apiClient,
      ),
      LibraryCategory.series => _SeriesGrid(
        key: const ValueKey('series'),
        future: _seriesFuture,
        kind: _kindForCategory(),
        apiClient: widget.apiClient,
      ),
      LibraryCategory.music => _AlbumGrid(
        key: const ValueKey('music'),
        future: _musicFuture,
        kind: _kindForCategory(),
        apiClient: widget.apiClient,
      ),
      LibraryCategory.artists => _ArtistGrid(
        key: const ValueKey('artists'),
        future: _artistsFuture,
        kind: _kindForCategory(),
        apiClient: widget.apiClient,
      ),
    };
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.selected, required this.onChanged});

  final LibraryCategory selected;
  final ValueChanged<LibraryCategory> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FocusTraversalGroup(
      child: Row(
        children: [
          _CategoryPill(
            label: l10n.categoryMovies,
            selected: selected == LibraryCategory.movies,
            autofocus: true,
            onSelect: () => onChanged(LibraryCategory.movies),
          ),
          const SizedBox(width: 10),
          _CategoryPill(
            label: l10n.categorySeries,
            selected: selected == LibraryCategory.series,
            onSelect: () => onChanged(LibraryCategory.series),
          ),
          const SizedBox(width: 10),
          _CategoryPill(
            label: l10n.categoryMusic,
            selected: selected == LibraryCategory.music,
            onSelect: () => onChanged(LibraryCategory.music),
          ),
          const SizedBox(width: 10),
          _CategoryPill(
            label: l10n.categoryArtists,
            selected: selected == LibraryCategory.artists,
            onSelect: () => onChanged(LibraryCategory.artists),
          ),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatefulWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onSelect,
    this.autofocus = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelect;
  final bool autofocus;

  @override
  State<_CategoryPill> createState() => _CategoryPillState();
}

class _CategoryPillState extends State<_CategoryPill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (hasFocus) => setState(() => _focused = hasFocus),
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.select)) {
          widget.onSelect();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected
                ? offscreenPurple
                : _focused
                ? Colors.white.withAlpha(15)
                : Colors.white.withAlpha(8),
            borderRadius: const BorderRadius.all(Radius.circular(20)),
            border: Border.all(
              color: _focused && !widget.selected
                  ? offscreenPurple.withAlpha(120)
                  : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: widget.selected
                  ? Colors.white
                  : _focused
                  ? Colors.white.withAlpha(220)
                  : Colors.white.withAlpha(160),
              fontSize: 16,
              fontWeight: widget.selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _MovieGrid extends StatelessWidget {
  const _MovieGrid({
    required this.future,
    required this.kind,
    required this.apiClient,
    super.key,
  });

  final Future<List<MovieSummary>> future;
  final String kind;
  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<MovieSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (snapshot.hasError) return const ConnectionError();
        final items = snapshot.data ?? [];
        if (items.isEmpty) return _EmptyCategory(label: l10n.categoryMovies);
        return _MediaGridView(
          itemCount: items.length,
          kind: kind,
          builder: (index) => MediaCard(
            title: items[index].title,
            subtitle: items[index].year?.toString(),
            posterUrl: items[index].posterUrl,
            license: items[index].license,
            kind: kind,
            onSelect: () =>
                MovieDetailScreen.open(context, apiClient, items[index].id),
          ),
        );
      },
    );
  }
}

class _SeriesGrid extends StatelessWidget {
  const _SeriesGrid({
    required this.future,
    required this.kind,
    required this.apiClient,
    super.key,
  });

  final Future<List<SeriesSummary>> future;
  final String kind;
  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<SeriesSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (snapshot.hasError) return const ConnectionError();
        final items = snapshot.data ?? [];
        if (items.isEmpty) return _EmptyCategory(label: l10n.categorySeries);
        return _MediaGridView(
          itemCount: items.length,
          kind: kind,
          builder: (index) => MediaCard(
            title: items[index].title,
            subtitle: items[index].year?.toString(),
            kind: kind,
            onSelect: () =>
                SeriesScreen.open(context, apiClient, items[index].id),
          ),
        );
      },
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  const _AlbumGrid({
    required this.future,
    required this.kind,
    required this.apiClient,
    super.key,
  });

  /// The albums, and the tracks that are in none.
  final Future<(List<AlbumSummary>, List<Track>)> future;
  final String kind;
  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<(List<AlbumSummary>, List<Track>)>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (snapshot.hasError) return const ConnectionError();
        final (items, loose) = snapshot.data!;
        if (items.isEmpty && loose.isEmpty) {
          return _EmptyCategory(label: l10n.categoryMusic);
        }
        return _MediaGridView(
          itemCount: items.length + (loose.isEmpty ? 0 : 1),
          kind: kind,
          builder: (index) => index < items.length
              ? MediaCard(
                  title: items[index].title,
                  subtitle: items[index].year?.toString(),
                  kind: kind,
                  onSelect: () =>
                      AlbumScreen.open(context, apiClient, items[index].id),
                )
              : MediaCard(
                  title: l10n.looseTracks,
                  kind: kind,
                  onSelect: () => LooseTracksScreen.open(context, apiClient),
                ),
        );
      },
    );
  }
}

class _ArtistGrid extends StatelessWidget {
  const _ArtistGrid({
    required this.future,
    required this.kind,
    required this.apiClient,
    super.key,
  });

  final Future<List<ArtistSummary>> future;
  final String kind;
  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<ArtistSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (snapshot.hasError) return const ConnectionError();
        final items = snapshot.data ?? [];
        if (items.isEmpty) return _EmptyCategory(label: l10n.categoryArtists);
        return _MediaGridView(
          itemCount: items.length,
          kind: kind,
          builder: (index) => MediaCard(
            title: items[index].name,
            kind: kind,
            onSelect: () =>
                ArtistScreen.open(context, apiClient, items[index].id),
          ),
        );
      },
    );
  }
}

class _MediaGridView extends StatelessWidget {
  const _MediaGridView({
    required this.itemCount,
    required this.kind,
    required this.builder,
  });

  final int itemCount;
  final String kind;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) {
    final cardWidth = 150.0;
    final cardHeight = kind == 'album' || kind == 'artist'
        ? cardWidth
        : cardWidth * 1.5;

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(40, 0, 40, 40),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: cardWidth + 20,
        mainAxisExtent: cardHeight + 20,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: itemCount,
      itemBuilder: (context, index) => builder(index),
    );
  }
}

class _EmptyCategory extends StatelessWidget {
  const _EmptyCategory({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.folder_open_rounded,
            size: 48,
            color: Colors.white.withAlpha(30),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.libraryEmpty(label),
            style: TextStyle(color: Colors.white.withAlpha(80), fontSize: 15),
          ),
        ],
      ),
    );
  }
}
