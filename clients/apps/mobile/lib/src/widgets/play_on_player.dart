import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import '../remote/remote_actions.dart';
import '../remote/remote_controller.dart';

/// Starts [item] on the chosen player, or adds it to its queue.
class PlayOnPlayer extends StatelessWidget {
  const PlayOnPlayer({required this.remote, required this.item, super.key});

  final RemoteController remote;
  final PlayItem item;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return ListenableBuilder(
      listenable: remote,
      builder: (context, _) {
        final name = remote.renderer?.name;
        if (name == null) {
          return Text(l10n.remoteHint, textAlign: TextAlign.center);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.tv_rounded),
              label: Text(l10n.remotePlayOn(name)),
              onPressed: () => unawaited(
                askRemote(
                  context,
                  remote.send(OpenCommand(item)),
                  done: l10n.remoteSent(name),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              icon: const Icon(Icons.playlist_add_rounded),
              label: Text(l10n.remoteAddToQueue),
              onPressed: () => unawaited(
                askRemote(
                  context,
                  remote.enqueue(item),
                  done: l10n.remoteQueued,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
