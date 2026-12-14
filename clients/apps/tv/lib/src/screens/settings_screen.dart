import 'package:flutter/material.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import 'devices_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context);
    if (scope == null) {
      return const Center(child: Icon(Icons.settings, size: 64));
    }
    final l10n = OffscreenLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final address = scope.controller.choice?.address;

    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.navSettings, style: textTheme.headlineMedium),
          const SizedBox(height: 24),
          Text(l10n.settingsServer, style: textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            address?.toString() ?? l10n.connectionThisComputer,
            style: TextStyle(color: Colors.white.withAlpha(160), fontSize: 16),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              TvButton(
                label: l10n.serverChange,
                onSelect: () => scope.changeServer(context),
              ),
              // Devices are managed from the machine of the server only.
              if (scope.controller.localAccess)
                TvButton(
                  label: l10n.devicesTitle,
                  onSelect: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          DevicesScreen(controller: scope.controller),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
