import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../widgets/detail_page.dart';
import '../widgets/list_row.dart';
import 'episode_player_screen.dart';

class SeriesScreen extends StatelessWidget {
  const SeriesScreen({
    required this.apiClient,
    required this.seriesId,
    super.key,
  });

  final OffscreenApiClient apiClient;
  final int seriesId;

  static Future<void> open(
    BuildContext context,
    OffscreenApiClient apiClient,
    int seriesId,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SeriesScreen(apiClient: apiClient, seriesId: seriesId),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return DetailPage<SeriesDetail>(
      load: () => apiClient.getSeriesDetail(seriesId),
      builder: (context, series) =>
          _SeriesBody(apiClient: apiClient, series: series),
    );
  }
}

class _SeriesBody extends StatefulWidget {
  const _SeriesBody({required this.apiClient, required this.series});

  final OffscreenApiClient apiClient;
  final SeriesDetail series;

  @override
  State<_SeriesBody> createState() => _SeriesBodyState();
}

class _SeriesBodyState extends State<_SeriesBody> {
  int _season = 0;
  final _nodes = <int, FocusNode>{};

  FocusNode _node(Episode episode) => _nodes.putIfAbsent(
    episode.id,
    () => FocusNode(debugLabel: 'episode-${episode.id}'),
  );

  @override
  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  Future<void> _play(Episode episode) async {
    var last = episode;
    await EpisodePlayerScreen.open(
      context,
      apiClient: widget.apiClient,
      series: widget.series,
      episode: episode,
      onPlaying: (playing) => last = playing,
    );
    if (!mounted) return;
    // Back on the last episode watched, which may be of another season.
    setState(
      () => _season = widget.series.seasons.indexWhere(
        (season) => season.episodes.any((other) => other.id == last.id),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final node = _node(last)..requestFocus();
      if (node.context case final context?) Scrollable.ensureVisible(context);
    });
  }

  static String _seasonName(OffscreenLocalizations l10n, Season season) =>
      season.title ??
      (season.number == 0
          ? l10n.seasonSpecials
          : l10n.seasonLabel(season.number));

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context).textTheme;
    final series = widget.series;
    final season = series.seasons[_season];

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              series.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.headlineLarge,
            ),
          ),
          if (series.year != null)
            Text(
              '${series.year}',
              style: TextStyle(
                color: Colors.white.withAlpha(180),
                fontSize: 18,
              ),
            ),
          if (series.overview case final overview?) ...[
            const SizedBox(height: 8),
            Text(overview, maxLines: 3, style: theme.bodyLarge),
          ],
          const SizedBox(height: 20),
          if (series.seasons.length > 1)
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final (index, other) in series.seasons.indexed)
                  MergeSemantics(
                    child: Semantics(
                      selected: index == _season,
                      child: TvButton(
                        label: _seasonName(l10n, other),
                        icon: index == _season ? Icons.check_rounded : null,
                        onSelect: () => setState(() => _season = index),
                      ),
                    ),
                  ),
              ],
            )
          else
            Semantics(
              header: true,
              child: Text(_seasonName(l10n, season), style: theme.titleLarge),
            ),
          const SizedBox(height: 12),
          for (final (index, episode) in season.episodes.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: ListRow(
                key: ValueKey('episode-${episode.id}'),
                title: episode.title ?? l10n.episodeLabel(episode.number),
                subtitle: [
                  if (episode.title != null) l10n.episodeLabel(episode.number),
                  if (episode.runtimeMinutes case final minutes?)
                    l10n.detailRuntime(minutes),
                ].join('  ·  '),
                number: episode.number,
                focusNode: _node(episode),
                autofocus: index == 0,
                onSelect: () => _play(episode),
              ),
            ),
        ],
      ),
    );
  }
}
