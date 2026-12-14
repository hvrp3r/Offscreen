import 'dart:async';
import 'dart:convert';

import 'package:offscreen_api/offscreen_api.dart';

/// The events connection of a core, as the TV sees it.
class FakeEventSocket implements EventSocket {
  final _messages = StreamController<String>();

  /// What the TV told the core.
  final sent = <Map<String, dynamic>>[];
  bool closed = false;

  Iterable<Map<String, dynamic>> payloads(String type) => sent
      .where((message) => message['type'] == type)
      .map((message) => message['payload'] as Map<String, dynamic>);

  /// As a command of a remote arrives.
  void command(RendererCommand command) => _messages.add(
    jsonEncode({'type': 'command', 'payload': command.toJson()}),
  );

  void drop() => unawaited(_messages.close());

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void send(String message) =>
      sent.add(jsonDecode(message) as Map<String, dynamic>);

  @override
  Future<void> close() async => closed = true;
}

/// For the tests that no remote takes part in.
Future<EventSocket> silentEvents(
  Uri url,
  Map<String, String> headers,
  ServerCertificate? certificate,
) async => FakeEventSocket();
