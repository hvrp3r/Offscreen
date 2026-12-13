import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../player_screen.dart';
import '../playback_scope.dart';

class MovieDetailScreen extends StatefulWidget {
  const MovieDetailScreen({
    required this.apiClient,
    required this.movieId,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final int movieId;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    int movieId,
  ) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            MovieDetailScreen(apiClient: apiClient, movieId: movieId),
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

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        (event.logicalKey == LogicalKeyboardKey.escape ||
            event.logicalKey == LogicalKeyboardKey.goBack)) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _keyScope({
    required Key key,
    required bool autofocus,
    required Widget child,
  }) {
    return Focus(
      key: key,
      autofocus: autofocus,
      onKeyEvent: _onKey,
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Scaffold(
      body: FutureBuilder<MovieDetail?>(
        future: _movieFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _keyScope(
              key: const ValueKey('loading'),
              autofocus: true,
              child: const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final movie = snapshot.data;
          if (movie == null) {
            return _keyScope(
              key: const ValueKey('error'),
              autofocus: true,
              child: Center(
                child: Text(
                  l10n.detailLoadError,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            );
          }
          return _keyScope(
            key: const ValueKey('detail'),
            autofocus: false,
            child: _MovieDetailBody(movie: movie),
          );
        },
      ),
    );
  }
}

class _MovieDetailBody extends StatelessWidget {
  const _MovieDetailBody({required this.movie});

  final MovieDetail movie;

  void _play(BuildContext context, String filePath) {
    final player = PlaybackScope.playerFactoryOf(context)();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(media: Uri.file(filePath), player: player),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final filePath = movie.filePath;
    final details = [
      if (movie.year != null) movie.year.toString(),
      if (movie.runtimeMinutes != null)
        l10n.detailRuntime(movie.runtimeMinutes!),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 40, 40, 40),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const _Poster(kind: 'movie'),
          const SizedBox(width: 40),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  movie.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    details.join('  ·  '),
                    style: TextStyle(
                      color: Colors.white.withAlpha(180),
                      fontSize: 18,
                    ),
                  ),
                ],
                if (filePath != null) ...[
                  const SizedBox(height: 32),
                  _PlayButton(
                    label: l10n.detailPlay,
                    onSelect: () => _play(context, filePath),
                  ),
                ],
              ],
            ),
          ),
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
      child: SizedBox(
        width: 200,
        height: 300,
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
              size: 60,
              color: Colors.white.withAlpha(40),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.label, required this.onSelect});

  final String label;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return FocusableItem(
      autofocus: true,
      onSelect: onSelect,
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: offscreenPurple,
          borderRadius: BorderRadius.all(Radius.circular(8)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.play_arrow_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
