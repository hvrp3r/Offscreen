import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'player_screen.dart';
import 'playback_scope.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';

export 'screens/home_screen.dart';
export 'screens/library_screen.dart';
export 'screens/movie_detail_screen.dart';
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

class _Home extends StatelessWidget {
  const _Home({this.apiClient});

  final OffscreenApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final client = apiClient;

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
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          label: l10n.navSettings,
        ),
      ],
      screens: [
        HomeScreen(apiClient: client),
        LibraryScreen(apiClient: client),
        const Center(child: Icon(Icons.settings, size: 64)),
      ],
    );
  }
}
