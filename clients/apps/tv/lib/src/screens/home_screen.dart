import 'package:flutter/material.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'package:offscreen_api/offscreen_api.dart';

import '../widgets/connection_error.dart';
import '../widgets/media_card.dart';
import 'movie_detail_screen.dart';
import 'series_screen.dart';
import 'track_list_screens.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({required this.apiClient, super.key});

  final OffscreenApiClient apiClient;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<RecentItem>> _recentFuture;

  @override
  void initState() {
    super.initState();
    _recentFuture = widget.apiClient.getRecentlyAdded();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return FutureBuilder<List<RecentItem>>(
      future: _recentFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }

        if (snapshot.hasError) return const ConnectionError();

        final items = snapshot.data ?? [];

        if (items.isEmpty) {
          return _EmptyHome(message: l10n.homeEmpty);
        }

        return ListView(
          padding: const EdgeInsets.only(top: 24, bottom: 40),
          children: [
            _HeroBanner(item: items.first),
            const SizedBox(height: 32),
            _SectionRow(
              title: l10n.recentlyAdded,
              items: items,
              apiClient: widget.apiClient,
            ),
          ],
        );
      },
    );
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.add_circle_outline_rounded,
            size: 56,
            color: Colors.white.withAlpha(40),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyLarge
                ?.copyWith(color: Colors.white.withAlpha(100)),
          ),
        ],
      ),
    );
  }
}

class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.item});

  final RecentItem item;

  @override
  Widget build(BuildContext context) {
    final colors = gradientForKind(item.kind);
    final icon = iconForKind(item.kind);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 40),
      child: ClipRRect(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        child: SizedBox(
          height: 220,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [colors[0], colors[1], colors[0].withAlpha(200)],
                  ),
                ),
                child: const SizedBox.expand(),
              ),
              Positioned(
                right: 40,
                top: 0,
                bottom: 0,
                child: Icon(icon, size: 120, color: Colors.white.withAlpha(20)),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 120,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black.withAlpha(180)],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 32,
                bottom: 24,
                right: 200,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                    if (item.year != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.year.toString(),
                        style: TextStyle(
                          color: Colors.white.withAlpha(180),
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionRow extends StatelessWidget {
  const _SectionRow({
    required this.title,
    required this.items,
    required this.apiClient,
  });

  final String title;
  final List<RecentItem> items;
  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 40, bottom: 16),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: Colors.white.withAlpha(220)),
          ),
        ),
        SizedBox(
          height: 250,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 40),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final item = items[index];
              return MediaCard(
                title: item.title,
                subtitle: item.year?.toString(),
                kind: item.kind,
                autofocus: index == 0,
                onSelect: switch (item.kind) {
                  'movie' => () => MovieDetailScreen.open(
                    context,
                    apiClient,
                    item.id,
                  ),
                  'series' => () => SeriesScreen.open(
                    context,
                    apiClient,
                    item.id,
                  ),
                  'album' => () => AlbumScreen.open(
                    context,
                    apiClient,
                    item.id,
                  ),
                  _ => null,
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
