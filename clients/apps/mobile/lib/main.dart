import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'src/screens/core_gate.dart';
import 'src/screens/home_screen.dart';
import 'src/screens/library_screen.dart';
import 'src/screens/remote_screen.dart';
import 'src/screens/server_address_screen.dart';
import 'src/screens/settings_screen.dart';

void main() {
  runApp(
    OffscreenMobileApp(
      controller: CoreController(
        store: PreferencesCoreChoiceStore(),
        clientFor: (baseUrl) => OffscreenApiClient(baseUrl: baseUrl),
      ),
    ),
  );
}

class OffscreenMobileApp extends StatefulWidget {
  const OffscreenMobileApp({this.apiClient, this.controller, super.key})
    : assert(apiClient != null || controller != null);

  /// A server that is already there. Ignored when there is a [controller].
  final OffscreenApiClient? apiClient;
  final CoreController? controller;

  @override
  State<OffscreenMobileApp> createState() => _OffscreenMobileAppState();
}

class _OffscreenMobileAppState extends State<OffscreenMobileApp> {
  @override
  void initState() {
    super.initState();
    widget.controller?.load();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return MaterialApp(
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      builder: controller == null
          ? null
          : (context, child) => ConnectionScope(
              controller: controller,
              changeServer: (context) =>
                  ServerAddressScreen.change(context, controller),
              child: child!,
            ),
      home: controller == null
          ? _Shell(apiClient: widget.apiClient!)
          : CoreGate(builder: (client) => _Shell(apiClient: client)),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell({required this.apiClient});

  final OffscreenApiClient apiClient;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(apiClient: widget.apiClient),
          LibraryScreen(apiClient: widget.apiClient),
          const RemoteScreen(),
          const SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        backgroundColor: theme.colorScheme.surface,
        indicatorColor: offscreenPurple.withAlpha(40),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home),
            label: l10n.navHome,
          ),
          NavigationDestination(
            icon: const Icon(Icons.video_library_outlined),
            selectedIcon: const Icon(Icons.video_library),
            label: l10n.navLibrary,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_remote_outlined),
            selectedIcon: const Icon(Icons.settings_remote),
            label: l10n.navRemote,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: l10n.navSettings,
          ),
        ],
      ),
    );
  }
}
