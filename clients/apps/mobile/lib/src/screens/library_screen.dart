import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../remote/remote_controller.dart';
import '../widgets/connection_error.dart';
import '../widgets/media_card.dart';
import 'movie_detail_screen.dart';

enum LibraryCategory { movies, series, music }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    required this.apiClient,
    required this.remote,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final RemoteController remote;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  LibraryCategory _category = LibraryCategory.movies;
  late Future<List<MovieSummary>> _moviesFuture;
  late Future<List<SeriesSummary>> _seriesFuture;
  late Future<List<AlbumSummary>> _albumsFuture;

  @override
  void initState() {
    super.initState();
    // Only the shown category is listened to, so the others must not report
    // their errors as unhandled.
    _moviesFuture = widget.apiClient.getMovies()..ignore();
    _seriesFuture = widget.apiClient.getSeries()..ignore();
    _albumsFuture = widget.apiClient.getAlbums()..ignore();
  }

  String _kindForCategory() => switch (_category) {
    LibraryCategory.movies => 'movie',
    LibraryCategory.series => 'series',
    LibraryCategory.music => 'album',
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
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
      ),
    );
  }

  Widget _buildContent() {
    return switch (_category) {
      LibraryCategory.movies => _MovieGrid(
        key: const ValueKey('movies'),
        future: _moviesFuture,
        kind: _kindForCategory(),
        apiClient: widget.apiClient,
        remote: widget.remote,
      ),
      LibraryCategory.series => _SeriesGrid(
        key: const ValueKey('series'),
        future: _seriesFuture,
        kind: _kindForCategory(),
      ),
      LibraryCategory.music => _AlbumGrid(
        key: const ValueKey('music'),
        future: _albumsFuture,
        kind: _kindForCategory(),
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

    return Wrap(
      spacing: 8,
      children: [
        _CategoryChip(
          label: l10n.categoryMovies,
          selected: selected == LibraryCategory.movies,
          onTap: () => onChanged(LibraryCategory.movies),
        ),
        _CategoryChip(
          label: l10n.categorySeries,
          selected: selected == LibraryCategory.series,
          onTap: () => onChanged(LibraryCategory.series),
        ),
        _CategoryChip(
          label: l10n.categoryMusic,
          selected: selected == LibraryCategory.music,
          onTap: () => onChanged(LibraryCategory.music),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? offscreenPurple : Colors.white.withAlpha(8),
                borderRadius: const BorderRadius.all(Radius.circular(20)),
              ),
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white.withAlpha(160),
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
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
    required this.remote,
    super.key,
  });

  final Future<List<MovieSummary>> future;
  final String kind;
  final OffscreenApiClient apiClient;
  final RemoteController remote;

  static String? _subtitle(MovieSummary movie) {
    final parts = [movie.year?.toString(), movie.license].nonNulls;
    return parts.isEmpty ? null : parts.join('  ·  ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<MovieSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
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
            subtitle: _subtitle(items[index]),
            kind: kind,
            onTap: () => MovieDetailScreen.open(
              context,
              apiClient,
              items[index].id,
              remote: remote,
            ),
          ),
        );
      },
    );
  }
}

class _SeriesGrid extends StatelessWidget {
  const _SeriesGrid({required this.future, required this.kind, super.key});

  final Future<List<SeriesSummary>> future;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<SeriesSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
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
          ),
        );
      },
    );
  }
}

class _AlbumGrid extends StatelessWidget {
  const _AlbumGrid({required this.future, required this.kind, super.key});

  final Future<List<AlbumSummary>> future;
  final String kind;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<AlbumSummary>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (snapshot.hasError) return const ConnectionError();
        final items = snapshot.data ?? [];
        if (items.isEmpty) return _EmptyCategory(label: l10n.categoryMusic);
        return _MediaGridView(
          itemCount: items.length,
          kind: kind,
          builder: (index) => MediaCard(
            title: items[index].title,
            subtitle: items[index].year?.toString(),
            kind: kind,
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
    final cardWidth = 120.0;
    final cardHeight = kind == 'album' ? cardWidth : cardWidth * 1.5;

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: cardWidth + 16,
        mainAxisExtent: cardHeight + 16,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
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
            size: 40,
            color: Colors.white.withAlpha(30),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.libraryEmpty(label),
            style: TextStyle(color: Colors.white.withAlpha(80), fontSize: 14),
          ),
        ],
      ),
    );
  }
}
