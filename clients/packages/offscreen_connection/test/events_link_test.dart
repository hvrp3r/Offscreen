import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

class _Socket implements EventSocket {
  final controller = StreamController<String>();
  final sent = <String>[];
  bool closed = false;

  @override
  Stream<String> get messages => controller.stream;

  @override
  void send(String message) => sent.add(message);

  @override
  Future<void> close() async => closed = true;
}

class _Core {
  final sockets = <_Socket>[];
  bool down = false;
  bool authorized = true;
  int unpaired = 0;

  late final client = OffscreenApiClient(
    baseUrl: 'http://localhost:9090',
    httpClient: MockClient(
      (request) async => http.Response(
        jsonEncode({
          'status': 'ok',
          'version': '1',
          'local': false,
          'authorized': authorized,
        }),
        200,
      ),
    ),
    eventConnector: (url, headers, certificate) async {
      if (down || !authorized) throw const _Refused();
      final socket = _Socket();
      sockets.add(socket);
      return socket;
    },
  )..onUnpaired = () => unpaired++;
}

class _Refused implements Exception {
  const _Refused();
}

void main() {
  const retry = Duration(seconds: 2);

  testWidgets('gives the events, and opens again once lost', (tester) async {
    final core = _Core();
    final events = <CoreEvent>[];
    var opened = 0;
    var lost = 0;
    final link = EventsLink(
      client: core.client,
      onEvent: events.add,
      onOpen: () => opened++,
      onClosed: () => lost++,
    );
    addTearDown(link.dispose);

    await link.open();
    core.sockets.single.controller.add(
      '{"type":"renderer.registered","payload":{"rendererId":"a"}}',
    );
    await tester.pump();
    link.send('renderer.state', {'status': 'idle'});

    expect(events.single, isA<RendererRegistered>());
    expect(core.sockets.single.sent.single, contains('renderer.state'));

    core.down = true;
    unawaited(core.sockets.single.controller.close());
    await tester.pump();
    expect(link.isOpen, isFalse);
    expect(lost, 1);
    await tester.pump(retry);
    expect(core.sockets, hasLength(1));

    core.down = false;
    await tester.pump(retry);
    expect(core.sockets, hasLength(2));
    expect(opened, 2);
    expect(core.unpaired, 0);
  });

  testWidgets('tells a device that was revoked', (tester) async {
    final core = _Core()..authorized = false;
    final link = EventsLink(client: core.client, onEvent: (_) {});

    await link.open();
    await tester.pump();

    expect(core.unpaired, 1);
    link.dispose();
  });

  testWidgets('stops trying once disposed', (tester) async {
    final core = _Core()..down = true;
    final link = EventsLink(client: core.client, onEvent: (_) {});

    await link.open();
    link.dispose();
    core.down = false;
    await tester.pump(retry);

    expect(core.sockets, isEmpty);
  });
}
