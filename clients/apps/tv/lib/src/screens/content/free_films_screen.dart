import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../sources/source_widgets.dart';
import 'collection_screen.dart';
import 'content_failure.dart';

/// The collections of free films that the extensions of the core offer.
class FreeFilmsScreen extends StatefulWidget {
  const FreeFilmsScreen({required this.apiClient, super.key});

  final OffscreenApiClient apiClient;

  @override
  State<FreeFilmsScreen> createState() => _FreeFilmsScreenState();
}

class _FreeFilmsScreenState extends State<FreeFilmsScreen> {
  final _firstNode = FocusNode(debugLabel: 'first-collection');
  List<(String, ContentCollection)>? _collections;
  ContentFailure? _failure;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _firstNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final sources = await widget.apiClient.getContentSources();
      final collections = <(String, ContentCollection)>[
        for (final source in sources)
          for (final collection in await widget.apiClient.getContentCollections(
            source.id,
          ))
            (source.id, collection),
      ];
      if (mounted) setState(() => _collections = collections);
    } on ContentException catch (exception) {
      if (mounted) setState(() => _failure = exception.failure);
    }
  }

  Future<void> _retry() async {
    setState(() => _failure = null);
    await _load();
    // The retry button is gone.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _firstNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.navFreeFilms,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 20),
          Expanded(child: _content(l10n)),
        ],
      ),
    );
  }

  Widget _content(OffscreenLocalizations l10n) {
    if (_failure case final failure?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SourceStatus(contentFailureMessage(l10n, failure), isError: true),
          const SizedBox(height: 20),
          TvButton(label: l10n.sourceRetry, onSelect: _retry),
        ],
      );
    }

    final collections = _collections;
    if (collections == null) {
      return Align(
        alignment: Alignment.topLeft,
        child: SourceStatus(l10n.contentLoading, busy: true),
      );
    }
    if (collections.isEmpty) {
      return Text(l10n.contentEmpty);
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 40),
      itemCount: collections.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        final (sourceId, collection) = collections[index];
        return Align(
          alignment: Alignment.centerLeft,
          child: _CollectionTile(
            collection: collection,
            focusNode: index == 0 ? _firstNode : null,
            onSelect: () => CollectionScreen.open(
              context,
              widget.apiClient,
              sourceId,
              collection,
            ),
          ),
        );
      },
    );
  }
}

class _CollectionTile extends StatelessWidget {
  const _CollectionTile({
    required this.collection,
    required this.onSelect,
    this.focusNode,
  });

  final ContentCollection collection;
  final VoidCallback onSelect;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      child: FocusableItem(
        focusNode: focusNode,
        onSelect: onSelect,
        focusScale: 1.02,
        child: Container(
          width: 640,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          decoration: const BoxDecoration(
            color: Color(0x14FFFFFF),
            borderRadius: BorderRadius.all(Radius.circular(6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(collection.title, style: textTheme.titleLarge),
              if (collection.description case final description?) ...[
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    color: Colors.white.withAlpha(160),
                    fontSize: 15,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
