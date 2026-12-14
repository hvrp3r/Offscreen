import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'src/remote/remote_controller.dart';
import 'src/screens/core_gate.dart';
import 'src/screens/home_screen.dart';
import 'src/screens/library_screen.dart';
import 'src/screens/pairing_screen.dart';
import 'src/screens/remote_screen.dart';
import 'src/screens/server_address_screen.dart';
import 'src/screens/settings_screen.dart';
import 'src/share/send_sheet.dart';
import 'src/share/shared_content.dart';

void main() {
  runApp(
    OffscreenMobileApp(
      controller: CoreController(
        store: PreferencesCoreChoiceStore(),
        clientFor: OffscreenApiClient.new,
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

class _OffscreenMobileAppState extends State<OffscreenMobileApp>
    with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    // Registered before the app, to take pairing links from its navigator.
    WidgetsBinding.instance.addObserver(this);
    unawaited(_start());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _start() async {
    final launch = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    await widget.controller?.load();
    final link = PairingLink.tryParse(launch);
    if (link != null && mounted) await _pairFrom(link);
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation information) async {
    final link = PairingLink.tryParse('${information.uri}');
    if (link != null) unawaited(_pairFrom(link));
    // No page has an address. Android passes on the one of a shared file, which
    // must not open a second home over the app.
    return true;
  }

  // Any app or web page can open such a link, so the user confirms it.
  Future<void> _pairFrom(PairingLink link) async {
    final controller = widget.controller;
    final context = _navigator.currentContext;
    if (controller == null || context == null) return;
    final l10n = OffscreenLocalizations.of(context);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.pairingConfirmLink(link.name)),
        content: Text(l10n.securityCode(securityCodeOf(link.fingerprint))),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.sourceCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.pairingSubmit),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    _navigator.currentState?.popUntil((route) => route.isFirst);
    final failure = await controller.pairFromLink(
      link,
      deviceName: defaultDeviceName(l10n),
      platform: Platform.operatingSystem,
    );
    if (failure != null) {
      _messenger.currentState?.showSnackBar(
        SnackBar(content: Text(pairingFailureMessage(l10n, failure))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return MaterialApp(
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      // A link that starts the app is not a route of its own.
      onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => _home()),
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(builder: (_) => _home()),
      ],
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
    );
  }

  Widget _home() => widget.controller == null
      ? _Shell(apiClient: widget.apiClient!)
      : CoreGate(builder: (client) => _Shell(apiClient: client));
}

class _Shell extends StatefulWidget {
  const _Shell({required this.apiClient});

  final OffscreenApiClient apiClient;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 0;
  late final _remote = RemoteController(widget.apiClient)..start();
  late final AppLifecycleListener _lifecycle;
  late final _shares = ShareInbox(
    (content) => unawaited(SendSheet.show(context, _remote, content)),
  );

  @override
  void initState() {
    super.initState();
    // No connection is held while the app is in the background.
    _lifecycle = AppLifecycleListener(
      onHide: _remote.stop,
      onShow: _remote.start,
    );
    _shares.open();
  }

  @override
  void dispose() {
    _shares.close();
    _lifecycle.dispose();
    _remote.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeScreen(apiClient: widget.apiClient, remote: _remote),
          LibraryScreen(apiClient: widget.apiClient, remote: _remote),
          RemoteScreen(remote: _remote),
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
