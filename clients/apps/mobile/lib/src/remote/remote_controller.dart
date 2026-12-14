import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

/// The players this phone can drive, and what the chosen one is doing.
class RemoteController extends ChangeNotifier {
  RemoteController(this.client);

  final OffscreenApiClient client;

  EventsLink? _link;
  List<Renderer> _renderers = const [];
  String? _selectedId;
  Future<void> _sending = Future.value();
  bool _disposed = false;

  /// Whether what is shown is live.
  bool get online => _link?.isOpen ?? false;

  List<Renderer> get renderers => _renderers;

  /// The chosen player, or the first one.
  Renderer? get renderer =>
      _renderers.where((r) => r.id == _selectedId).firstOrNull ??
      _renderers.firstOrNull;

  void start() {
    if (_link != null || _disposed) return;
    final link = EventsLink(
      client: client,
      onEvent: _onEvent,
      onOpen: notifyListeners,
      onClosed: () {
        _renderers = const [];
        notifyListeners();
      },
    );
    _link = link;
    unawaited(link.open());
  }

  /// Closes the connection, while the app is not shown.
  void stop() {
    _link?.dispose();
    _link = null;
    _renderers = const [];
    if (!_disposed) notifyListeners();
  }

  void select(String rendererId) {
    _selectedId = rendererId;
    notifyListeners();
  }

  /// Sends a command to the chosen player. Returns why it failed, or null.
  Future<RemoteFailure?> send(RendererCommand command) =>
      _ask((id) => client.sendCommand(id, command));

  Future<RemoteFailure?> enqueue(PlayItem item) =>
      _ask((id) => client.addToQueue(id, item));

  Future<RemoteFailure?> moveInQueue(String entryId, int position) =>
      _ask((id) => client.moveInQueue(id, entryId, position));

  Future<RemoteFailure?> removeFromQueue(String entryId) =>
      _ask((id) => client.removeFromQueue(id, entryId));

  Future<RemoteFailure?> clearQueue() => _ask(client.clearQueue);

  /// Requests reach the player in the order they were made.
  Future<RemoteFailure?> _ask(Future<void> Function(String id) request) {
    final target = renderer;
    if (target == null) return Future.value(RemoteFailure.noRenderer);

    final result = _sending.then((_) async {
      try {
        await request(target.id);
        return null;
      } on RemoteException catch (exception) {
        return exception.failure;
      }
    });
    _sending = result;
    return result;
  }

  void _onEvent(CoreEvent event) {
    switch (event) {
      case RenderersChanged(:final renderers):
        _renderers = renderers;
      case PlaybackStateChanged(:final rendererId, :final state):
        _renderers = [
          for (final renderer in _renderers)
            renderer.id == rendererId ? renderer.withState(state) : renderer,
        ];
      case QueueChanged(:final rendererId, :final items):
        _renderers = [
          for (final renderer in _renderers)
            renderer.id == rendererId ? renderer.withQueue(items) : renderer,
        ];
      case RendererRegistered() || CommandReceived():
        return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _link?.dispose();
    _link = null;
    super.dispose();
  }
}
