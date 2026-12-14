import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'server_certificate.dart';

enum PlaybackStatus { idle, playing, paused, buffering, ended, error }

/// An audio or subtitle track of what plays.
class MediaTrack {
  const MediaTrack(this.id, {this.title, this.language});

  factory MediaTrack.fromJson(Map<String, dynamic> json) => MediaTrack(
    json['id'] as String,
    title: json['title'] as String?,
    language: json['language'] as String?,
  );

  /// Turns subtitles off.
  static const none = 'no';

  final String id;
  final String? title;
  final String? language;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': ?title,
    'language': ?language,
  };

  @override
  bool operator ==(Object other) =>
      other is MediaTrack &&
      other.id == id &&
      other.title == title &&
      other.language == language;

  @override
  int get hashCode => Object.hash(id, title, language);
}

List<MediaTrack> _tracks(Object? json) => [
  for (final track in json as List<dynamic>? ?? const [])
    MediaTrack.fromJson(track as Map<String, dynamic>),
];

/// Something to play: a film of the library, a video on the web, or a file
/// sent by a device.
class PlayItem {
  const PlayItem.movie(int this.movieId, {this.versionId, this.title})
    : url = null,
      mediaId = null;

  const PlayItem.link(String this.url, {this.title})
    : movieId = null,
      versionId = null,
      mediaId = null;

  const PlayItem.shared(String this.mediaId, {this.title})
    : movieId = null,
      versionId = null,
      url = null;

  /// Returns null for an item this version does not know.
  static PlayItem? fromJson(Map<String, dynamic> json) {
    final title = json['title'] as String?;
    if (json['movieId'] case final num movieId) {
      return PlayItem.movie(
        movieId.toInt(),
        versionId: (json['versionId'] as num?)?.toInt(),
        title: title,
      );
    }
    if (json['url'] case final String url) {
      return PlayItem.link(url, title: title);
    }
    if (json['mediaId'] case final String mediaId) {
      return PlayItem.shared(mediaId, title: title);
    }
    return null;
  }

  final int? movieId;
  final int? versionId;
  final String? url;
  final String? mediaId;

  /// Given by the core to what it forwards.
  final String? title;

  Map<String, dynamic> toJson() => {
    'movieId': ?movieId,
    'versionId': ?versionId,
    'url': ?url,
    'mediaId': ?mediaId,
    'title': ?title,
  };
}

/// An item waiting for its turn on a player.
class QueueEntry {
  const QueueEntry(this.id, this.item);

  final String id;
  final PlayItem item;

  static List<QueueEntry> listFromJson(Object? json) => [
    for (final entry in json as List<dynamic>? ?? const [])
      if (PlayItem.fromJson(
            (entry as Map<String, dynamic>)['item'] as Map<String, dynamic>,
          )
          case final item?)
        QueueEntry(entry['id'] as String, item),
  ];
}

/// What a player is doing.
class RendererState {
  const RendererState({
    this.status = PlaybackStatus.idle,
    this.title,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 100,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
    this.audioTrack,
    this.subtitleTrack,
  });

  factory RendererState.fromJson(Map<String, dynamic> json) => RendererState(
    status:
        PlaybackStatus.values.asNameMap()[json['status']] ??
        PlaybackStatus.idle,
    title: json['title'] as String?,
    position: Duration(milliseconds: (json['positionMs'] as num? ?? 0).toInt()),
    duration: Duration(milliseconds: (json['durationMs'] as num? ?? 0).toInt()),
    volume: (json['volume'] as num? ?? 100).toDouble(),
    audioTracks: _tracks(json['audioTracks']),
    subtitleTracks: _tracks(json['subtitleTracks']),
    audioTrack: json['audioTrack'] as String?,
    subtitleTrack: json['subtitleTrack'] as String?,
  );

  final PlaybackStatus status;
  final String? title;
  final Duration position;
  final Duration duration;

  /// Between 0 and 100.
  final double volume;

  final List<MediaTrack> audioTracks;
  final List<MediaTrack> subtitleTracks;

  /// The id of the track heard, if known.
  final String? audioTrack;

  /// The id of the subtitles shown, or [MediaTrack.none].
  final String? subtitleTrack;

  Map<String, dynamic> toJson() => {
    'status': status.name,
    'title': ?title,
    'positionMs': position.inMilliseconds,
    'durationMs': duration.inMilliseconds,
    'volume': volume,
    'audioTracks': [for (final track in audioTracks) track.toJson()],
    'subtitleTracks': [for (final track in subtitleTracks) track.toJson()],
    'audioTrack': ?audioTrack,
    'subtitleTrack': ?subtitleTrack,
  };
}

/// A player connected to the core.
class Renderer {
  const Renderer({
    required this.id,
    required this.name,
    this.state = const RendererState(),
    this.queue = const [],
  });

  factory Renderer.fromJson(Map<String, dynamic> json) => Renderer(
    id: json['id'] as String,
    name: json['name'] as String,
    state: RendererState.fromJson(json['state'] as Map<String, dynamic>),
    queue: QueueEntry.listFromJson(json['queue']),
  );

  final String id;
  final String name;
  final RendererState state;
  final List<QueueEntry> queue;

  Renderer withState(RendererState state) =>
      Renderer(id: id, name: name, state: state, queue: queue);

  Renderer withQueue(List<QueueEntry> queue) =>
      Renderer(id: id, name: name, state: state, queue: queue);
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
      'audioTrack' => AudioTrackCommand(json['trackId'] as String),
      'subtitleTrack' => SubtitleTrackCommand(json['trackId'] as String),
      'open' => switch (PlayItem.fromJson(
        json['item'] as Map<String, dynamic>,
      )) {
        final item? => OpenCommand(item),
        null => null,
      },
      'next' => const NextCommand(),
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

class AudioTrackCommand extends RendererCommand {
  const AudioTrackCommand(this.trackId);

  final String trackId;

  @override
  Map<String, dynamic> toJson() => {
    'command': 'audioTrack',
    'trackId': trackId,
  };
}

class SubtitleTrackCommand extends RendererCommand {
  const SubtitleTrackCommand(this.trackId);

  final String trackId;

  @override
  Map<String, dynamic> toJson() => {
    'command': 'subtitleTrack',
    'trackId': trackId,
  };
}

/// Plays an item now.
class OpenCommand extends RendererCommand {
  const OpenCommand(this.item);

  final PlayItem item;

  @override
  Map<String, dynamic> toJson() => {'command': 'open', 'item': item.toJson()};
}

/// Plays the first item of the queue. The core answers it itself.
class NextCommand extends RendererCommand {
  const NextCommand();

  @override
  Map<String, dynamic> toJson() => {'command': 'next'};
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
        case 'queue.changed':
          return QueueChanged(
            payload['rendererId'] as String,
            QueueEntry.listFromJson(payload['items']),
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

class QueueChanged extends CoreEvent {
  const QueueChanged(this.rendererId, this.items);

  final String rendererId;
  final List<QueueEntry> items;
}

class CommandReceived extends CoreEvent {
  const CommandReceived(this.command);

  final RendererCommand command;
}

/// Music sent to the core for a player to play.
class SharedMedia {
  const SharedMedia({required this.id, required this.name});

  final String id;
  final String name;
}

enum RemoteFailure {
  noRenderer,
  unreachable,
  unsupported,
  tooLarge,
  queueFull,
  unknown,
}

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
