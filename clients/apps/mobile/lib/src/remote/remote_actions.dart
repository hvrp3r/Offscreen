import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import 'remote_controller.dart';

String remoteFailureMessage(
  OffscreenLocalizations l10n,
  RemoteFailure failure,
) => switch (failure) {
  RemoteFailure.queueFull => l10n.remoteQueueFull,
  RemoteFailure.unsupported => l10n.shareUnsupported,
  RemoteFailure.tooLarge => l10n.shareTooLarge,
  RemoteFailure.noRenderer ||
  RemoteFailure.unreachable ||
  RemoteFailure.unknown => l10n.remoteFailed,
};

/// Waits for [request] with a vibration under the finger, then says [done] or
/// why it could not be delivered.
Future<bool> askRemote(
  BuildContext context,
  Future<RemoteFailure?> request, {
  String? done,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = OffscreenLocalizations.of(context);
  unawaited(HapticFeedback.lightImpact());

  final failure = await request;
  final message = failure == null ? done : remoteFailureMessage(l10n, failure);
  if (message != null) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  return failure == null;
}

Future<bool> pressRemote(
  BuildContext context,
  RemoteController remote,
  RendererCommand command,
) => askRemote(context, remote.send(command));
