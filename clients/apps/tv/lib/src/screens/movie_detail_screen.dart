import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../player_screen.dart';
import '../playback_scope.dart';
import '../widgets/content_failure.dart';
import 'sources/source_widgets.dart';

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
    required Widget child,
    bool takesFocus = true,
  }) {
    return Focus(
      key: key,
      autofocus: takesFocus,
      canRequestFocus: takesFocus,
      onKeyEvent: _onKey,
      child: child,
    );
  }

  MediaAccess? _access() {
    final certificate = widget.apiClient.certificate;
    return certificate == null
        ? null
        : MediaAccess(
            headers: widget.apiClient.authorizationHeaders,
            certificate: certificate.pem,
            certificateName: ServerCertificate.name,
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
              child: const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final movie = snapshot.data;
          if (movie == null) {
            return _keyScope(
              key: const ValueKey('error'),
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
            takesFocus: !movie.versions.any((version) => version.available),
            child: _MovieDetailBody(
              apiClient: widget.apiClient,
              movie: movie,
              access: _access(),
            ),
          );
        },
      ),
    );
  }
}

class _MovieDetailBody extends StatefulWidget {
  const _MovieDetailBody({
    required this.apiClient,
    required this.movie,
    required this.access,
  });

  final OffscreenApiClient apiClient;
  final MovieDetail movie;

  /// What the player needs to read the files of the core.
  final MediaAccess? access;

  @override
  State<_MovieDetailBody> createState() => _MovieDetailBodyState();
}

class _MovieDetailBodyState extends State<_MovieDetailBody> {
  late final Map<int, FocusNode> _nodes = {
    for (final version in widget.movie.versions)
      version.id: FocusNode(debugLabel: 'version-${version.id}'),
  };
  bool _resolving = false;
  ContentFailure? _failure;

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _play(MovieVersion version) async {
    if (_resolving) return;
    final Uri media;
    MediaAccess? access;
    if (version.file case final file?) {
      media = widget.apiClient.streamUrl(file.id);
      access = widget.access;
    } else {
      setState(() {
        _resolving = true;
        _failure = null;
      });
      final content = version.content!;
      try {
        media = await widget.apiClient.resolveContent(
          content.sourceId,
          content.itemId,
        );
      } on ContentException catch (exception) {
        if (!mounted) return;
        setState(() {
          _resolving = false;
          _failure = exception.failure;
        });
        return;
      }
      if (!mounted) return;
      setState(() => _resolving = false);
      // Left while the address was coming.
      if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    }

    unawaited(widget.apiClient.markVersionUsed(widget.movie.id, version.id));
    final player = PlaybackScope.playerFactoryOf(context)();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          media: media,
          player: player,
          title: widget.movie.title,
          access: access,
        ),
      ),
    );
    if (mounted) {
      _nodes[version.id]!.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final movie = widget.movie;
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
          _Poster(kind: 'movie', url: movie.posterUrl),
          const SizedBox(width: 40),
          Expanded(
            child: SingleChildScrollView(
              // Room for the focus ring of a scaled row.
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(height: 32),
                  Text(
                    l10n.detailVersions,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final version in movie.versions) ...[
                    const SizedBox(height: 10),
                    _VersionRow(
                      version: version,
                      focusNode: _nodes[version.id]!,
                      autofocus: version.id == movie.preferredVersionId,
                      onSelect: () => _play(version),
                    ),
                  ],
                  // A fixed height, so that the versions do not move.
                  SizedBox(
                    height: 40,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: _status(l10n),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget? _status(OffscreenLocalizations l10n) {
    if (_resolving) return SourceStatus(l10n.contentResolving, busy: true);
    if (_failure case final failure?) {
      return SourceStatus(contentFailureMessage(l10n, failure), isError: true);
    }
    return null;
  }
}

class _Poster extends StatelessWidget {
  const _Poster({required this.kind, this.url});

  final String kind;
  final Uri? url;

  @override
  Widget build(BuildContext context) {
    final placeholder = Center(
      child: Icon(
        iconForKind(kind),
        size: 60,
        color: Colors.white.withAlpha(40),
      ),
    );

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
          child: url == null
              ? placeholder
              : Image.network(
                  url.toString(),
                  fit: BoxFit.contain,
                  cacheWidth: 400,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => placeholder,
                ),
        ),
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.version,
    required this.focusNode,
    required this.autofocus,
    required this.onSelect,
  });

  final MovieVersion version;
  final FocusNode focusNode;
  final bool autofocus;
  final VoidCallback onSelect;

  static String? _size(OffscreenLocalizations l10n, int? bytes) {
    if (bytes == null) return null;
    const megabyte = 1000 * 1000;
    return bytes < 1000 * megabyte
        ? l10n.versionSizeMegabytes((bytes / megabyte).ceil())
        : l10n.versionSizeGigabytes(bytes / (1000 * megabyte));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final details = [
      if (!version.available) l10n.versionUnavailable,
      if (version.file case final file?) ...[
        file.name,
        ?_size(l10n, file.size),
      ],
      if (version.content case final content?) ...[
        content.licenseName,
        ?content.credit,
      ],
    ];

    final row = Container(
      width: 640,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: Color(0x14FFFFFF),
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
      child: Row(
        children: [
          Icon(
            version.available ? Icons.play_arrow_rounded : Icons.block_rounded,
            color: Colors.white,
            size: 32,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  version.source,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details.join('  ·  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withAlpha(170),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: version.available,
      child: version.available
          ? FocusableItem(
              focusNode: focusNode,
              autofocus: autofocus,
              onSelect: onSelect,
              focusScale: 1.02,
              child: row,
            )
          : Opacity(opacity: 0.5, child: row),
    );
  }
}
