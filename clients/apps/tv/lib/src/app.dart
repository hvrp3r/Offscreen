import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'player_screen.dart';
import 'playback_scope.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/sources/sources_screen.dart';

export 'screens/home_screen.dart';
export 'screens/library_screen.dart';
export 'screens/movie_detail_screen.dart';
export 'screens/sources/sources_screen.dart';
export 'widgets/media_card.dart';

class OffscreenTvApp extends StatelessWidget {
  const OffscreenTvApp({
    super.key,
    this.apiClient,
    this.initialMedia,
    this.playerFactory,
  });

  final OffscreenApiClient? apiClient;
  final Uri? initialMedia;
  final OffscreenPlayer Function()? playerFactory;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      builder: (context, child) => PlaybackScope(
        playerFactory: playerFactory,
        child: child!,
      ),
      onGenerateRoute: (_) => MaterialPageRoute<void>(
        builder: (_) => _Home(apiClient: apiClient),
      ),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(
          builder: (_) => _Home(apiClient: apiClient),
        ),
        if (initialMedia case final media? when playerFactory != null)
          MaterialPageRoute<void>(
            builder: (_) =>
                PlayerScreen(media: media, player: playerFactory!()),
          ),
      ],
    );
  }
}

class _Home extends StatefulWidget {
  const _Home({this.apiClient});

  final OffscreenApiClient? apiClient;

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  // The home and library screens load once, so they are rebuilt on changes.
  int _libraryRevision = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final client = widget.apiClient;

    if (client == null) {
      return Scaffold(
        body: Center(child: Text(l10n.welcome)),
      );
    }

    return TvShell(
      destinations: [
        TvDestination(
          icon: Icons.home_outlined,
          selectedIcon: Icons.home,
          label: l10n.navHome,
        ),
        TvDestination(
          icon: Icons.video_library_outlined,
          selectedIcon: Icons.video_library,
          label: l10n.navLibrary,
        ),
        TvDestination(
          icon: Icons.dns_outlined,
          selectedIcon: Icons.dns,
          label: l10n.navSources,
        ),
        TvDestination(
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          label: l10n.navSettings,
        ),
      ],
      screens: [
        HomeScreen(
          key: ValueKey('home-$_libraryRevision'),
          apiClient: client,
        ),
        LibraryScreen(
          key: ValueKey('library-$_libraryRevision'),
          apiClient: client,
        ),
        SourcesScreen(
          apiClient: client,
          onLibraryChanged: () => setState(() => _libraryRevision++),
        ),
        const Center(child: Icon(Icons.settings, size: 64)),
      ],
    );
  }
}
