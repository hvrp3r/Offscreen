import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'player_screen.dart';
import 'playback_scope.dart';
import 'remote/active_playback.dart';
import 'remote/remote_receiver.dart';
import 'screens/connection/connection_setup_screen.dart';
import 'screens/connection/core_gate.dart';
import 'screens/home_screen.dart';
import 'screens/library_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sources/sources_screen.dart';

export 'music/music_player_screen.dart';
export 'music/play_queue.dart';
export 'screens/connection/connection_setup_screen.dart';
export 'screens/connection/pairing_screen.dart';
export 'screens/connection/server_address_screen.dart';
export 'screens/devices_screen.dart';
export 'screens/episode_player_screen.dart';
export 'screens/home_screen.dart';
export 'screens/library_screen.dart';
export 'screens/movie_detail_screen.dart';
export 'screens/series_screen.dart';
export 'screens/settings_screen.dart';
export 'screens/sources/sources_screen.dart';
export 'screens/track_list_screens.dart';
export 'widgets/list_row.dart';
export 'widgets/media_card.dart';
export 'widgets/qr_code.dart';

class OffscreenTvApp extends StatefulWidget {
  const OffscreenTvApp({
    super.key,
    this.apiClient,
    this.controller,
    this.initialMedia,
    this.playerFactory,
  });

  /// A core that is already there. Ignored when there is a [controller].
  final OffscreenApiClient? apiClient;
  final CoreController? controller;
  final Uri? initialMedia;
  final OffscreenPlayer Function()? playerFactory;

  @override
  State<OffscreenTvApp> createState() => _OffscreenTvAppState();
}

class _OffscreenTvAppState extends State<OffscreenTvApp> {
  late final AppLifecycleListener _lifecycle;
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _playback = ActivePlayback();

  @override
  void initState() {
    super.initState();
    widget.controller?.load();
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await widget.controller?.shutDown();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _playback.dispose();
    super.dispose();
  }

  Widget _home() => widget.controller == null
      ? _Home(apiClient: widget.apiClient)
      : CoreGate(builder: (client) => _Home(apiClient: client));

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final playerFactory = widget.playerFactory;

    return MaterialApp(
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      builder: (context, child) {
        final app = PlaybackScope(
          playerFactory: playerFactory,
          active: _playback,
          child: RemoteReceiver(
            apiClient: widget.apiClient,
            playback: _playback,
            navigator: _navigator,
            messenger: _messenger,
            child: child!,
          ),
        );
        if (controller == null) return app;
        return ConnectionScope(
          controller: controller,
          changeServer: (context) =>
              ConnectionSetupScreen.change(context, controller),
          child: app,
        );
      },
      onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => _home()),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(builder: (_) => _home()),
        if (widget.initialMedia case final media? when playerFactory != null)
          MaterialPageRoute<void>(
            builder: (_) => PlayerScreen(media: media, player: playerFactory()),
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
  // The content sources fill the library in the background, so it is fetched
  // again each time it is chosen.
  int _libraryVisits = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final client = widget.apiClient;

    if (client == null) {
      return Scaffold(body: Center(child: Text(l10n.welcome)));
    }

    return TvShell(
      onSelected: (index) {
        if (index == 1) setState(() => _libraryVisits++);
      },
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
        HomeScreen(key: ValueKey('home-$_libraryRevision'), apiClient: client),
        LibraryScreen(
          key: ValueKey('library-$_libraryRevision'),
          apiClient: client,
          refresh: _libraryVisits,
        ),
        SourcesScreen(
          apiClient: client,
          onLibraryChanged: () => setState(() => _libraryRevision++),
        ),
        const SettingsScreen(),
      ],
    );
  }
}
