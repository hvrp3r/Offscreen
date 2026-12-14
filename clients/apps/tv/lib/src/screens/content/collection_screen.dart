import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../../playback_scope.dart';
import '../../player_screen.dart';
import '../../widgets/film_card.dart';
import '../sources/source_widgets.dart';
import 'content_failure.dart';

/// The films of a collection, played from the address the core resolves.
class CollectionScreen extends StatefulWidget {
  const CollectionScreen({
    required this.apiClient,
    required this.sourceId,
    required this.collection,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final String sourceId;
  final ContentCollection collection;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    String sourceId,
    ContentCollection collection,
  ) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CollectionScreen(
          apiClient: apiClient,
          sourceId: sourceId,
          collection: collection,
        ),
      ),
    );
  }

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  // Always there, so that the Back key works while the films load.
  final _backNode = FocusNode(debugLabel: 'back');
  final _films = <(ContentItem, FocusNode)>[];
  String? _nextCursor;
  bool _loading = true;
  bool _resolving = false;
  ContentFailure? _loadFailure;
  ContentFailure? _playFailure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _backNode.dispose();
    for (final (_, node) in _films) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final first = _films.length;
    try {
      final page = await widget.apiClient.getContentItems(
        widget.sourceId,
        widget.collection.id,
        cursor: _nextCursor,
      );
      if (!mounted) return;
      setState(() {
        _films.addAll([
          for (final film in page.items)
            (film, FocusNode(debugLabel: 'film-${film.id}')),
        ]);
        _nextCursor = page.nextCursor;
        _loading = false;
      });
      // Moves on to the new films, from the control that asked for them.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && first < _films.length && _isCurrent) {
          _films[first].$2.requestFocus();
        }
      });
    } on ContentException catch (exception) {
      if (!mounted) return;
      setState(() {
        _loadFailure = exception.failure;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadFailure = null;
    });
    await _load();
  }

  bool get _isCurrent => ModalRoute.of(context)?.isCurrent ?? false;

  Future<void> _play(ContentItem film, FocusNode node) async {
    if (_resolving) return;
    setState(() {
      _resolving = true;
      _playFailure = null;
    });

    final Uri media;
    try {
      media = await widget.apiClient.resolveContent(widget.sourceId, film.id);
    } on ContentException catch (exception) {
      if (!mounted) return;
      setState(() {
        _resolving = false;
        _playFailure = exception.failure;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _resolving = false);
    // Left while the address was coming.
    if (!_isCurrent) return;

    final player = PlaybackScope.playerFactoryOf(context)();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            PlayerScreen(media: media, player: player, title: film.title),
      ),
    );
    if (mounted) node.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: TvBackScope(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TvButton(
                    label: l10n.sourceBack,
                    icon: Icons.arrow_back_rounded,
                    focusNode: _backNode,
                    autofocus: true,
                    onSelect: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Text(
                      widget.collection.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineMedium,
                    ),
                  ),
                ],
              ),
              // A fixed height, so that the films do not move.
              SizedBox(height: 48, child: Center(child: _status(l10n))),
              Expanded(child: _grid(l10n)),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _status(OffscreenLocalizations l10n) {
    if (_resolving) return SourceStatus(l10n.contentResolving, busy: true);
    if (_loading) return SourceStatus(l10n.contentLoading, busy: true);
    if ((_playFailure ?? _loadFailure) case final failure?) {
      return SourceStatus(contentFailureMessage(l10n, failure), isError: true);
    }
    if (_films.isEmpty) return SourceStatus(l10n.contentCollectionEmpty);
    return null;
  }

  Widget _grid(OffscreenLocalizations l10n) {
    final more = _loadFailure != null
        ? l10n.sourceRetry
        : _nextCursor != null
        ? l10n.contentMore
        : null;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(8),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: FilmCard.width + 20,
              mainAxisExtent: FilmCard.height,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: _films.length,
            itemBuilder: (context, index) {
              final (film, node) = _films[index];
              return Center(
                child: FilmCard(
                  film: film,
                  focusNode: node,
                  onSelect: () => _play(film, node),
                ),
              );
            },
          ),
        ),
        if (more != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 40),
              child: Center(
                child: TvButton(label: more, onSelect: _loadMore),
              ),
            ),
          ),
      ],
    );
  }
}
