import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import '../remote/remote_actions.dart';
import '../remote/remote_controller.dart';

/// What waits for its turn on the player.
class QueueSection extends StatelessWidget {
  const QueueSection({required this.remote, required this.queue, super.key});

  final RemoteController remote;
  final List<QueueEntry> queue;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 32),
        Semantics(
          header: true,
          child: Text(
            l10n.remoteQueue,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final (index, entry) in queue.indexed)
          _Entry(
            key: ValueKey(entry.id),
            remote: remote,
            entry: entry,
            index: index,
            last: index == queue.length - 1,
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            FilledButton.tonalIcon(
              icon: const Icon(Icons.skip_next_rounded),
              label: Text(l10n.remoteNext),
              onPressed: () =>
                  unawaited(pressRemote(context, remote, const NextCommand())),
            ),
            TextButton(
              onPressed: () =>
                  unawaited(askRemote(context, remote.clearQueue())),
              child: Text(l10n.remoteClearQueue),
            ),
          ],
        ),
      ],
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.remote,
    required this.entry,
    required this.index,
    required this.last,
    super.key,
  });

  final RemoteController remote;
  final QueueEntry entry;
  final int index;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final title = entry.item.title ?? '';
    void move(int position) =>
        unawaited(askRemote(context, remote.moveInQueue(entry.id, position)));

    return Row(
      children: [
        Expanded(child: Text(title)),
        IconButton(
          tooltip: l10n.remoteMoveUp(title),
          icon: const Icon(Icons.arrow_upward_rounded),
          onPressed: index == 0 ? null : () => move(index - 1),
        ),
        IconButton(
          tooltip: l10n.remoteMoveDown(title),
          icon: const Icon(Icons.arrow_downward_rounded),
          onPressed: last ? null : () => move(index + 1),
        ),
        IconButton(
          tooltip: l10n.remoteRemove(title),
          icon: const Icon(Icons.close_rounded),
          onPressed: () =>
              unawaited(askRemote(context, remote.removeFromQueue(entry.id))),
        ),
      ],
    );
  }
}
