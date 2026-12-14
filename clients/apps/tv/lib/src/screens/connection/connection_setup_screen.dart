import 'package:flutter/material.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../sources/source_widgets.dart';
import 'server_address_screen.dart';

/// Lets the user choose between the core of this computer and a server.
class ConnectionSetupScreen extends StatelessWidget {
  const ConnectionSetupScreen({
    required this.controller,
    required this.onChosen,
    super.key,
  });

  final CoreController controller;
  final ValueChanged<CoreChoice> onChosen;

  /// Opens the screen over the app, then connects to the new choice.
  static Future<void> change(
    BuildContext context,
    CoreController controller,
  ) async {
    final navigator = Navigator.of(context);
    final choice = await navigator.push(
      MaterialPageRoute<CoreChoice>(
        builder: (context) => ConnectionSetupScreen(
          controller: controller,
          onChosen: (choice) => Navigator.of(context).pop(choice),
        ),
      ),
    );
    if (choice == null) return;
    navigator.popUntil((route) => route.isFirst);
    await controller.choose(choice);
  }

  Future<void> _chooseServer(BuildContext context) async {
    final address = await Navigator.of(context).push(
      MaterialPageRoute<Uri>(
        builder: (_) => ServerAddressScreen(controller: controller),
      ),
    );
    if (address != null && context.mounted) {
      onChosen(CoreChoice.network(address));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final onNetwork = controller.choice?.isThisComputer == false;
    final hint = TextStyle(color: Colors.white.withAlpha(140), fontSize: 15);

    return SourceFormPage(
      title: l10n.connectionTitle,
      children: [
        TvButton(
          label: l10n.connectionThisComputer,
          icon: Icons.computer_rounded,
          autofocus: !onNetwork,
          onSelect: () => onChosen(const CoreChoice.thisComputer()),
        ),
        const SizedBox(height: 8),
        Text(l10n.connectionThisComputerHint, style: hint),
        const SizedBox(height: 28),
        TvButton(
          label: l10n.connectionNetwork,
          icon: Icons.lan_rounded,
          autofocus: onNetwork,
          onSelect: () => _chooseServer(context),
        ),
        const SizedBox(height: 8),
        Text(l10n.connectionNetworkHint, style: hint),
      ],
    );
  }
}
