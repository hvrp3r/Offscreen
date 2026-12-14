import 'package:flutter/material.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';

import '../screens/sources/source_widgets.dart';

/// Takes the place of a part of the library that could not be fetched.
class ConnectionError extends StatelessWidget {
  const ConnectionError({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ConnectionScope.maybeOf(context);
    final l10n = OffscreenLocalizations.of(context);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SourceStatus(l10n.serverLost, isError: true),
          if (scope != null) ...[
            const SizedBox(height: 20),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                TvButton(
                  label: l10n.sourceRetry,
                  onSelect: scope.controller.connect,
                ),
                TvButton(
                  label: l10n.serverChange,
                  onSelect: () => scope.changeServer(context),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
