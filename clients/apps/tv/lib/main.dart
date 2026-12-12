import 'package:flutter/material.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

void main() {
  runApp(const OffscreenTvApp());
}

class OffscreenTvApp extends StatelessWidget {
  const OffscreenTvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      home: const _Home(),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home();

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
        Center(child: Text(l10n.welcome, style: Theme.of(context).textTheme.headlineMedium)),
        const Center(child: Icon(Icons.video_library, size: 64)),
        const Center(child: Icon(Icons.settings, size: 64)),
      ],
    );
  }
}
