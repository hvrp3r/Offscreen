import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import 'remote_controller.dart';

/// Sends a command with a vibration under the finger, and says when it could
/// not be delivered.
Future<bool> pressRemote(
  BuildContext context,
  RemoteController remote,
  RendererCommand command,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = OffscreenLocalizations.of(context).remoteFailed;
  unawaited(HapticFeedback.lightImpact());

  if (await remote.send(command) == null) return true;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(failed)));
  return false;
}
