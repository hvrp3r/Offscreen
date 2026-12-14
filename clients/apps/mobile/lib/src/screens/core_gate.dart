import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import 'pairing_screen.dart';
import 'server_address_screen.dart';

/// Shows [builder] once a server answers, and the way to get one until then.
class CoreGate extends StatelessWidget {
  const CoreGate({required this.builder, super.key});

  final Widget Function(OffscreenApiClient client) builder;

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context)!;
    final controller = scope.controller;
    final l10n = OffscreenLocalizations.of(context);
    final change = TextButton(
      onPressed: () => scope.changeServer(context),
      child: Text(l10n.serverChange),
    );

    return switch (controller.status) {
      CoreStatus.loading => const Scaffold(),
      CoreStatus.unset => ServerAddressScreen(
        controller: controller,
        onChosen: (address) => controller.choose(CoreChoice.network(address)),
      ),
      CoreStatus.connecting => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(strokeWidth: 2),
              const SizedBox(height: 16),
              Text(l10n.sourceConnecting),
              const SizedBox(height: 16),
              change,
            ],
          ),
        ),
      ),
      CoreStatus.failed => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.serverUnreachable('${controller.choice?.address}'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: controller.connect,
                  child: Text(l10n.sourceRetry),
                ),
                const SizedBox(height: 8),
                change,
              ],
            ),
          ),
        ),
      ),
      CoreStatus.needsPairing => PairingScreen(
        controller: controller,
        onChangeServer: () => scope.changeServer(context),
      ),
      CoreStatus.connected => KeyedSubtree(
        key: ValueKey(controller.revision),
        child: builder(controller.client!),
      ),
    };
  }
}
