import 'package:flutter/material.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context);
    if (scope == null) {
      return const Center(child: Icon(Icons.settings, size: 48));
    }
    final l10n = OffscreenLocalizations.of(context);

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          ListTile(
            leading: const Icon(Icons.dns_outlined),
            title: Text(l10n.settingsServer),
            subtitle: Text('${scope.controller.choice?.address}'),
            trailing: TextButton(
              onPressed: () => scope.changeServer(context),
              child: Text(l10n.serverChange),
            ),
          ),
        ],
      ),
    );
  }
}
