import 'package:flutter/material.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

class RemoteScreen extends StatelessWidget {
  const RemoteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return SafeArea(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.settings_remote_rounded,
              size: 64,
              color: offscreenPurple.withAlpha(60),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.remoteNotConnected,
              style: TextStyle(
                color: Colors.white.withAlpha(100),
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
