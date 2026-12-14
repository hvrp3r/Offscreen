import 'package:flutter/material.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

/// Takes the place of a part of the library that could not be fetched.
class ConnectionError extends StatelessWidget {
  const ConnectionError({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context);
    final l10n = OffscreenLocalizations.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.serverLost, textAlign: TextAlign.center),
            if (scope != null) ...[
              const SizedBox(height: 16),
              FilledButton(
                onPressed: scope.controller.connect,
                child: Text(l10n.sourceRetry),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => scope.changeServer(context),
                child: Text(l10n.serverChange),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
