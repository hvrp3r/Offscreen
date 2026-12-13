import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'src/screens/home_screen.dart';
import 'src/screens/library_screen.dart';
import 'src/screens/remote_screen.dart';

const _defaultBaseUrl = 'http://localhost:8420';

void main() {
  final apiClient = OffscreenApiClient(baseUrl: _defaultBaseUrl);
  runApp(OffscreenMobileApp(apiClient: apiClient));
}

class OffscreenMobileApp extends StatelessWidget {
  const OffscreenMobileApp({required this.apiClient, super.key});

  final OffscreenApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => OffscreenLocalizations.of(context).appTitle,
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      home: _Shell(apiClient: apiClient),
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
          const Center(child: Icon(Icons.settings, size: 48)),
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
