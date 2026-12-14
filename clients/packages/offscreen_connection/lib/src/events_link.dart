import 'dart:async';
import 'dart:convert';

import 'package:offscreen_api/offscreen_api.dart';

/// Keeps the events connection of a client open, and opens it again when it
/// is lost.
class EventsLink {
  EventsLink({
    required this.client,
    required this.onEvent,
    this.onOpen,
    this.onClosed,
    this.retryDelay = const Duration(seconds: 2),
  });

  final OffscreenApiClient client;
  final void Function(CoreEvent event) onEvent;
  final void Function()? onOpen;
  final void Function()? onClosed;
  final Duration retryDelay;

  EventSocket? _socket;
  StreamSubscription<String>? _subscription;
  Timer? _retry;
  bool _disposed = false;

  bool get isOpen => _socket != null;

  Future<void> open() async {
    _retry?.cancel();
    if (_disposed) return;

    final EventSocket socket;
    try {
      socket = await client.connectEvents();
    } on Exception {
      await _checkStillPaired();
      _retryLater();
      return;
    }
    if (_disposed) {
      unawaited(socket.close());
      return;
    }

    _socket = socket;
    _subscription = socket.messages.listen(
      (message) {
        final event = CoreEvent.tryParse(message);
        if (event != null) onEvent(event);
      },
      onError: (Object _) {},
      onDone: _lost,
    );
    onOpen?.call();
  }

  void send(String type, Map<String, dynamic> payload) =>
      _socket?.send(jsonEncode({'type': type, 'payload': payload}));

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_socket?.close());
    _socket = null;
  }

  void _lost() {
    _socket = null;
    if (_disposed) return;
    onClosed?.call();
    _retryLater();
  }

  // A refused connection does not say why: the health does.
  Future<void> _checkStillPaired() async {
    final health = await client.checkHealth();
    if (!_disposed && health != null && !health.authorized) {
      client.onUnpaired?.call();
    }
  }

  void _retryLater() {
    if (_disposed) return;
    _retry = Timer(retryDelay, open);
  }
}
