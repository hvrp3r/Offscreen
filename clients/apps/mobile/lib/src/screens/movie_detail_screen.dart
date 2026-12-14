import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../remote/remote_controller.dart';
import '../widgets/play_on_player.dart';

class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({
    required this.apiClient,
    required this.movieId,
    this.remote,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final int movieId;

  /// Offers to play the movie on a player.
  final RemoteController? remote;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    int movieId, {
    RemoteController? remote,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MovieDetailScreen(
          apiClient: apiClient,
          movieId: movieId,
          remote: remote,
        ),
      ),
    );
  }

  @override
  State<MovieDetailScreen> createState() => _MovieDetailScreenState();
}

class _MovieDetailScreenState extends State<MovieDetailScreen> {
  late final Future<MovieDetail?> _movieFuture = widget.apiClient.getMovie(
    widget.movieId,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: FutureBuilder<MovieDetail?>(
        future: _movieFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            );
          }
          final movie = snapshot.data;
          if (movie == null) {
            return Center(
              child: Text(
                l10n.detailLoadError,
                style: Theme.of(context).textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            );
          }
          return _MovieDetailBody(movie: movie, remote: widget.remote);
        },
      ),
    );
  }
}

class _MovieDetailBody extends StatelessWidget {
  const _MovieDetailBody({required this.movie, required this.remote});

  final MovieDetail movie;
  final RemoteController? remote;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);
    final details = [
      if (movie.year != null) movie.year.toString(),
      if (movie.runtimeMinutes != null)
        l10n.detailRuntime(movie.runtimeMinutes!),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Poster(kind: 'movie'),
          const SizedBox(height: 20),
          Text(movie.title, style: theme.textTheme.headlineSmall),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              details.join('  ·  '),
              style: TextStyle(
                color: Colors.white.withAlpha(180),
                fontSize: 15,
              ),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(l10n.detailPlay),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: offscreenPurple,
            ),
          ),
          if (remote case final remote?) ...[
            const SizedBox(height: 12),
            PlayOnPlayer(
              remote: remote,
              item: PlayItem.movie(movie.id, title: movie.title),
            ),
          ],
        ],
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.kind});

  final String kind;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: gradientForKind(kind),
            ),
          ),
          child: Center(
            child: Icon(
              iconForKind(kind),
              size: 64,
              color: Colors.white.withAlpha(40),
            ),
          ),
        ),
      ),
    );
  }
}
