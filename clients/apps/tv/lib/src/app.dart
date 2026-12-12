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
          MaterialPageRoute<void>(builder: (_) => const _WelcomeScreen()),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(builder: (_) => const _WelcomeScreen()),
        if (initialMedia case final media? when playerFactory != null)
          MaterialPageRoute<void>(
            builder: (_) =>
                PlayerScreen(media: media, player: playerFactory!()),
          ),
      ],
    );
  }
}

class _WelcomeScreen extends StatelessWidget {
  const _WelcomeScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(child: Text(OffscreenLocalizations.of(context).welcome)),
    );
  }
}
