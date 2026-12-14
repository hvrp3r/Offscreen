import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../sources/source_widgets.dart';
import 'connection_setup_screen.dart';
import 'pairing_screen.dart';

/// Shows [builder] once a core answers, and the way to get one until then.
class CoreGate extends StatefulWidget {
  const CoreGate({required this.builder, super.key});

  final Widget Function(OffscreenApiClient client) builder;

  @override
  State<CoreGate> createState() => _CoreGateState();
}

class _CoreGateState extends State<CoreGate> {
  CoreStatus? _shown;

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context)!;
    final controller = scope.controller;
    // A screen that appears under another route, such as a playing media,
    // would take its focus, so it waits until that route is left.
    final covered = !(ModalRoute.isCurrentOf(context) ?? true);
    if (covered && _shown != controller.status) return const Scaffold();
    _shown = controller.status;
    final l10n = OffscreenLocalizations.of(context);
    final address = controller.choice?.address;
    Widget change({bool autofocus = false}) => TvButton(
      label: l10n.serverChange,
      autofocus: autofocus,
      onSelect: () => scope.changeServer(context),
    );

    final child = switch (controller.status) {
      CoreStatus.loading => const Scaffold(),
      CoreStatus.unset => ConnectionSetupScreen(
        controller: controller,
        onChosen: controller.choose,
      ),
      CoreStatus.connecting => _ConnectionPage(
        status: SourceStatus(
          address == null ? l10n.coreStarting : l10n.sourceConnecting,
          busy: true,
        ),
        actions: [change(autofocus: true)],
      ),
      CoreStatus.failed => _ConnectionPage(
        status: SourceStatus(
          address == null
              ? l10n.coreFailed
              : l10n.serverUnreachable('$address'),
          isError: true,
        ),
        actions: [
          TvButton(
            label: l10n.sourceRetry,
            autofocus: true,
            onSelect: controller.connect,
          ),
          change(),
        ],
      ),
      CoreStatus.needsPairing => PairingScreen(
        controller: controller,
        onChangeServer: () => scope.changeServer(context),
      ),
      CoreStatus.connected => KeyedSubtree(
        key: ValueKey(controller.revision),
        child: widget.builder(controller.client!),
      ),
    };

    // Each state has its own scope, so that its autofocus applies.
    return FocusScope(key: ValueKey(controller.status), child: child);
  }
}

class _ConnectionPage extends StatelessWidget {
  const _ConnectionPage({required this.status, required this.actions});

  final Widget status;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              status,
              const SizedBox(height: 24),
              Wrap(spacing: 14, runSpacing: 14, children: actions),
            ],
          ),
        ),
      ),
    );
  }
}
