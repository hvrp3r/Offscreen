import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import '../remote/remote_actions.dart';
import '../remote/remote_controller.dart';
import 'shared_content.dart';

/// Asks before anything another app shared reaches the player.
class SendSheet extends StatefulWidget {
  const SendSheet({required this.remote, required this.content, super.key});

  final RemoteController remote;
  final SharedContent content;

  static Future<void> show(
    BuildContext context,
    RemoteController remote,
    SharedContent content,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => SendSheet(remote: remote, content: content),
  );

  @override
  State<SendSheet> createState() => _SendSheetState();
}

class _SendSheetState extends State<SendSheet> {
  bool _sending = false;
  RemoteFailure? _failure;
  // Kept so that a second try does not upload the file again.
  PlayItem? _item;

  @override
  void dispose() {
    if (widget.content case SharedFile(:final path)) {
      unawaited(File(path).delete().then((_) {}, onError: (_) {}));
    }
    super.dispose();
  }

  Future<PlayItem> _prepare() async {
    switch (widget.content) {
      case SharedLink(:final url):
        return PlayItem.link(url);
      case SharedFile(:final path, :final name):
        final file = File(path);
        final int length;
        try {
          length = file.lengthSync();
        } on FileSystemException {
          throw const RemoteException(RemoteFailure.unknown);
        }
        final media = await widget.remote.client.sendMedia(
          name,
          file.openRead(),
          length,
        );
        return PlayItem.shared(media.id);
      case SharedProblem():
        throw const RemoteException(RemoteFailure.unknown);
    }
  }

  Future<void> _send({required bool queue}) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final l10n = OffscreenLocalizations.of(context);
    final name = widget.remote.renderer?.name ?? '';
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _sending = true;
      _failure = null;
    });

    RemoteFailure? failure;
    try {
      final item = _item ??= await _prepare();
      // Cancelled while the file was being sent: nothing is started.
      if (!mounted) return;
      failure = queue
          ? await widget.remote.enqueue(item)
          : await widget.remote.send(OpenCommand(item));
    } on RemoteException catch (exception) {
      failure = exception.failure;
    }
    if (!mounted) return;

    if (failure != null) {
      setState(() {
        _sending = false;
        _failure = failure;
      });
      return;
    }
    navigator.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(queue ? l10n.remoteQueued : l10n.remoteSent(name)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = OffscreenLocalizations.of(context);
    final theme = Theme.of(context);
    final (what, problem) = switch (widget.content) {
      SharedLink(:final url) => (url, null),
      SharedFile(:final name) => (name, null),
      SharedProblem(:final problem) => (
        null,
        switch (problem) {
          ShareProblem.noLink => l10n.shareNoLink,
          ShareProblem.tooLarge => l10n.shareTooLarge,
          ShareProblem.unreadable => l10n.shareUnreadable,
        },
      ),
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ListenableBuilder(
          listenable: widget.remote,
          builder: (context, _) {
            final name = widget.remote.renderer?.name;
            final ready = !_sending && name != null;

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    l10n.shareTitle,
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                const SizedBox(height: 12),
                if (what != null)
                  Text(what, maxLines: 3, overflow: TextOverflow.ellipsis),
                if (widget.content is SharedLink) ...[
                  const SizedBox(height: 4),
                  Text(l10n.shareLinkHint, style: theme.textTheme.bodySmall),
                ],
                if (problem != null) Text(problem),
                const SizedBox(height: 12),
                if (_sending)
                  Semantics(
                    liveRegion: true,
                    child: Column(
                      children: [
                        const LinearProgressIndicator(),
                        const SizedBox(height: 4),
                        Text(l10n.shareSending),
                      ],
                    ),
                  ),
                if (_failure case final failure?)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      remoteFailureMessage(l10n, failure),
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (what != null) ...[
                  if (name == null)
                    Text(l10n.remoteHint)
                  else ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      icon: const Icon(Icons.tv_rounded),
                      label: Text(l10n.remotePlayOn(name)),
                      onPressed: ready
                          ? () => unawaited(_send(queue: false))
                          : null,
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      icon: const Icon(Icons.playlist_add_rounded),
                      label: Text(l10n.remoteAddToQueue),
                      onPressed: ready
                          ? () => unawaited(_send(queue: true))
                          : null,
                    ),
                  ],
                ],
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.sourceCancel),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
