import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server_certificate.dart';

enum PlaybackStatus { idle, playing, paused, buffering, ended, error }

/// What a player is doing.
class RendererState {
  const RendererState({
    this.status = PlaybackStatus.idle,
    this.title,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 100,
  });

  factory RendererState.fromJson(Map<String, dynamic> json) => RendererState(
    status:
        PlaybackStatus.values.asNameMap()[json['status']] ??
        PlaybackStatus.idle,
    title: json['title'] as String?,
    position: Duration(milliseconds: (json['positionMs'] as num? ?? 0).toInt()),
    duration: Duration(milliseconds: (json['durationMs'] as num? ?? 0).toInt()),
    volume: (json['volume'] as num? ?? 100).toDouble(),
  );

  final PlaybackStatus status;
  final String? title;
  final Duration position;
  final Duration duration;

  /// Between 0 and 100.
  final double volume;

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'title': ?title,
    'positionMs': position.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'volume': volume,
  };
}

/// A player connected to the core.
class Renderer {
  const Renderer({
    required this.id,
    required this.name,
    this.state = const RendererState(),
  });

  factory Renderer.fromJson(Map<String, dynamic> json) => Renderer(
    id: json['id'] as String,
    name: json['name'] as String,
    state: RendererState.fromJson(json['state'] as Map<String, dynamic>),
  );

  final String id;
  final String name;
  final RendererState state;

  Renderer withState(RendererState state) =>
      Renderer(id: id, name: name, state: state);
}

enum NavigationKey { up, down, left, right, select, back }

/// What a remote asks of a player.
sealed class RendererCommand {
  const RendererCommand();

  /// Returns null for a command this version does not know.
  static RendererCommand? fromJson(Map<String, dynamic> json) {
    Duration milliseconds(String key) =>
        Duration(milliseconds: (json[key] as num).toInt());
    double volume() => (json['volume'] as num).toDouble();

    return switch (json['command']) {
      'play' => const PlayCommand(),
      'pause' => const PauseCommand(),
      'playPause' => const PlayPauseCommand(),
      'stop' => const StopCommand(),
      'seek' => SeekCommand(milliseconds('positionMs')),
      'seekBy' => SeekByCommand(milliseconds('offsetMs')),
      'volume' => VolumeCommand(volume()),
      'volumeBy' => VolumeByCommand(volume()),
      'navigate' => switch (NavigationKey.values.asNameMap()[json['key']]) {
        final key? => NavigateCommand(key),
        null => null,
      },
      _ => null,
    };
  }

  Map<String, dynamic> toJson();
}

class PlayCommand extends RendererCommand {
  const PlayCommand();

  @override
  Map<String, dynamic> toJson() => {'command': 'play'};
}

class PauseCommand extends RendererCommand {
  const PauseCommand();

  @override
  Map<String, dynamic> toJson() => {'command': 'pause'};
}

class PlayPauseCommand extends RendererCommand {
  const PlayPauseCommand();

  @override
  Map<String, dynamic> toJson() => {'command': 'playPause'};
}

class StopCommand extends RendererCommand {
  const StopCommand();

  @override
  Map<String, dynamic> toJson() => {'command': 'stop'};
}

class SeekCommand extends RendererCommand {
  const SeekCommand(this.position);

  final Duration position;

  @override
  Map<String, dynamic> toJson() => {
    'command': 'seek',
    'positionMs': position.inMilliseconds,
  };
}

class SeekByCommand extends RendererCommand {
  const SeekByCommand(this.offset);

  final Duration offset;

  @override
  Map<String, dynamic> toJson() => {
    'command': 'seekBy',
    'offsetMs': offset.inMilliseconds,
  };
}

class VolumeCommand extends RendererCommand {
  const VolumeCommand(this.volume);

  final double volume;

  @override
  Map<String, dynamic> toJson() => {'command': 'volume', 'volume': volume};
}

class VolumeByCommand extends RendererCommand {
  const VolumeByCommand(this.delta);

  final double delta;

  @override
  Map<String, dynamic> toJson() => {'command': 'volumeBy', 'volume': delta};
}

class NavigateCommand extends RendererCommand {
  const NavigateCommand(this.key);

  final NavigationKey key;

  @override
  Map<String, dynamic> toJson() => {'command': 'navigate', 'key': key.name};
}

/// What the core says on the events connection.
sealed class CoreEvent {
  const CoreEvent();

  /// Returns null for a message this version does not know.
  static CoreEvent? tryParse(String message) {
    try {
      final json = jsonDecode(message) as Map<String, dynamic>;
      final payload = json['payload'] as Map<String, dynamic>;
      switch (json['type']) {
        case 'renderers':
          return RenderersChanged([
            for (final renderer in payload['renderers'] as List<dynamic>)
              Renderer.fromJson(renderer as Map<String, dynamic>),
          ]);
        case 'renderer.registered':
          return RendererRegistered(payload['rendererId'] as String);
        case 'playback.state':
          return PlaybackStateChanged(
            payload['rendererId'] as String,
            RendererState.fromJson(payload['state'] as Map<String, dynamic>),
          );
        case 'command':
          final command = RendererCommand.fromJson(payload);
          return command == null ? null : CommandReceived(command);
        default:
          return null;
      }
    } on Object {
      // A message of another shape, from a core of another version.
      return null;
    }
  }
}

class RenderersChanged extends CoreEvent {
  const RenderersChanged(this.renderers);

  final List<Renderer> renderers;
}

class RendererRegistered extends CoreEvent {
  const RendererRegistered(this.rendererId);

  final String rendererId;
}

class PlaybackStateChanged extends CoreEvent {
  const PlaybackStateChanged(this.rendererId, this.state);

  final String rendererId;
  final RendererState state;
}

class CommandReceived extends CoreEvent {
  const CommandReceived(this.command);

  final RendererCommand command;
}

enum RemoteFailure { noRenderer, unreachable, unknown }

class RemoteException implements Exception {
  const RemoteException(this.failure);

  final RemoteFailure failure;

  @override
  String toString() => 'RemoteException: ${failure.name}';
}

/// The events connection to a core.
abstract interface class EventSocket {
  /// Done when the connection is lost or closed.
  Stream<String> get messages;

  void send(String message);

  Future<void> close();
}

typedef EventConnector = Future<EventSocket> Function(
  Uri url,
  Map<String, String> headers,
  ServerCertificate? certificate,
);

/// Opens the events connection, pinned to [certificate] for a server over the
/// network.
Future<EventSocket> openEventSocket(
  Uri url,
  Map<String, String> headers,
  ServerCertificate? certificate,
) async {
  final client = certificate == null
      ? null
      : pinnedDartClient(certificate.fingerprint);
  try {
    final socket = await WebSocket.connect(
      '$url',
      headers: headers,
      customClient: client,
    ).timeout(const Duration(seconds: 10));
    // Notices a server that left the network without closing.
    socket.pingInterval = const Duration(seconds: 10);
    return _IoEventSocket(socket);
  } finally {
    // The upgraded connection no longer belongs to the client.
    client?.close();
  }
}

class _IoEventSocket implements EventSocket {
  _IoEventSocket(this._socket);

  final WebSocket _socket;

  @override
  Stream<String> get messages =>
      _socket.where((message) => message is String).cast<String>();

  @override
  void send(String message) {
    if (_socket.readyState == WebSocket.open) _socket.add(message);
  }

  @override
  Future<void> close() => _socket.close();
}
