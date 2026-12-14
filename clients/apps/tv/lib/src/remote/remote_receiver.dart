import 'dart:async';

import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';

import 'active_playback.dart';
import 'remote_keys.dart';

/// Makes this TV a player that remotes can drive, while a core is connected.
class RemoteReceiver extends StatefulWidget {
  const RemoteReceiver({
    required this.playback,
    required this.navigator,
    required this.child,
    this.apiClient,
    super.key,
  });

  /// How often the position is told while nothing else changes.
  static const positionInterval = Duration(seconds: 1);

  /// A core that is already there, without a [ConnectionScope].
  final OffscreenApiClient? apiClient;
  final ActivePlayback playback;
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  @override
  State<RemoteReceiver> createState() => _RemoteReceiverState();
}

class _RemoteReceiverState extends State<RemoteReceiver> {
  final _keys = RemoteKeys();
  EventsLink? _link;
  RendererState _sent = const RendererState();
  Timer? _positionTimer;
  String _name = '';

  @override
  void initState() {
    super.initState();
    widget.playback.addListener(_report);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _name =
        hostDeviceName() ??
        OffscreenLocalizations.of(context).deviceDefaultName;

    final controller = ConnectionScope.maybeOf(context)?.controller;
    final client = controller == null
        ? widget.apiClient
        : controller.status == CoreStatus.connected
        ? controller.client
        : null;
    if (identical(client, _link?.client)) return;

    _link?.dispose();
    _link = null;
    if (client == null) return;
    final link = EventsLink(
      client: client,
      onEvent: _handle,
      onOpen: _register,
    );
    _link = link;
    unawaited(link.open());
  }

  @override
  void dispose() {
    widget.playback.removeListener(_report);
    _positionTimer?.cancel();
    _link?.dispose();
    _keys.dispose();
    super.dispose();
  }

  void _register() {
    _link?.send('renderer.register', {'name': _name});
    _send();
  }

  void _handle(CoreEvent event) {
    if (event is! CommandReceived) return;
    switch (event.command) {
      case NavigateCommand(:final key):
        if (!_keys.press(key) && key == NavigationKey.back) {
          unawaited(widget.navigator.currentState?.maybePop());
        }
      case final command:
        widget.playback.target?.handle(command);
    }
  }

  // Positions change many times a second: only the latest one of each interval
  // is told, and anything else at once.
  void _report() {
    final state = widget.playback.state;
    if (state.status != _sent.status ||
        state.title != _sent.title ||
        state.duration != _sent.duration ||
        state.volume != _sent.volume) {
      _send();
    } else if (state.position != _sent.position) {
      _positionTimer ??= Timer(RemoteReceiver.positionInterval, _send);
    }
  }

  void _send() {
    _positionTimer?.cancel();
    _positionTimer = null;
    _sent = widget.playback.state;
    _link?.send('renderer.state', _sent.toJson());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
