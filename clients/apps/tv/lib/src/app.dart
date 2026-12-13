import 'package:flutter/material.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'player_screen.dart';

class OffscreenTvApp extends StatelessWidget {
  const OffscreenTvApp({super.key, this.initialMedia, this.playerFactory});

  final Uri? initialMedia;
  final OffscreenPlayer Function()? playerFactory;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => const _HomeShell()),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(builder: (_) => const _HomeShell()),
        if (initialMedia case final media? when playerFactory != null)
          MaterialPageRoute<void>(
            builder: (_) =>
                PlayerScreen(media: media, player: playerFactory!()),
          ),
      ],
    );
  }
}

class _HomeShell extends StatelessWidget {
  const _HomeShell();

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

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
        Center(
          child: Text(
            l10n.welcome,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const Center(child: Icon(Icons.video_library, size: 64)),
        const Center(child: Icon(Icons.settings, size: 64)),
      ],
    );
  }
}
