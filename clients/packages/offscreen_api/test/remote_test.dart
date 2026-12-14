import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';

/// A core with the certificate of the tests, that records what it is told.
Future<(HttpServer, List<HttpRequest>, List<String>)> _server() async {
  final context = SecurityContext()
    ..useCertificateChain('test/certificate.pem')
    ..usePrivateKey('test/certificate.key');
  final server = await HttpServer.bindSecure('127.0.0.1', 0, context);
  final requests = <HttpRequest>[];
  final received = <String>[];
  server.listen((request) async {
    requests.add(request);
    final socket = await WebSocketTransformer.upgrade(request);
    socket.listen((message) => received.add(message as String));
    socket.add('{"type":"renderers","payload":{"renderers":[]}}');
  });
  addTearDown(() => server.close(force: true));
  return (server, requests, received);
}

Future<ServerCertificate> _certificate(int port) async =>
    (await fetchServerCertificate(Uri.parse('https://127.0.0.1:$port')))!;

void main() {
  test('every command survives the trip', () {
    const commands = <RendererCommand>[
      PlayCommand(),
      PauseCommand(),
      PlayPauseCommand(),
      StopCommand(),
      SeekCommand(Duration(seconds: 90)),
      SeekByCommand(Duration(seconds: -10)),
      VolumeCommand(40),
      VolumeByCommand(-10),
      NavigateCommand(NavigationKey.select),
      AudioTrackCommand('2'),
      SubtitleTrackCommand(MediaTrack.none),
      OpenCommand(PlayItem.movie(3, versionId: 4, title: 'Sintel')),
      OpenCommand(PlayItem.link('https://example.org/a.mp4')),
      OpenCommand(PlayItem.shared('a')),
      NextCommand(),
    ];

    for (final command in commands) {
      final parsed = RendererCommand.fromJson(
        jsonDecode(jsonEncode(command.toJson())) as Map<String, dynamic>,
      );
      expect(parsed.runtimeType, command.runtimeType);
      expect(parsed!.toJson(), command.toJson());
    }
  });

  test('messages of another version are ignored', () {
    for (final message in [
      'not json',
      '[]',
      '{"type":"later","payload":{}}',
      '{"type":"command","payload":{"command":"dance"}}',
      '{"type":"command","payload":{"command":"navigate","key":"home"}}',
      '{"type":"command","payload":{"command":"seek"}}',
      '{"type":"renderers","payload":{"renderers":[1]}}',
    ]) {
      expect(CoreEvent.tryParse(message), isNull, reason: message);
    }
  });

  test('reads the state of the players', () {
    final event = CoreEvent.tryParse(
      '{"type":"playback.state","payload":{"rendererId":"a","state":'
      '{"status":"paused","positionMs":1500,"durationMs":3000,"volume":40}}}',
    );

    final changed = event! as PlaybackStateChanged;
    expect(changed.rendererId, 'a');
    expect(changed.state.status, PlaybackStatus.paused);
    expect(changed.state.position, const Duration(milliseconds: 1500));
    expect(changed.state.volume, 40);
  });

  test('connects over TLS with the token, to the pinned server only', () async {
    final (server, requests, received) = await _server();
    final client = OffscreenApiClient(
      baseUrl: 'https://127.0.0.1:${server.port}',
      certificate: await _certificate(server.port),
      token: 'secret',
    );

    final socket = await client.connectEvents();
    final first = await socket.messages.first;
    socket.send('hello');
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(CoreEvent.tryParse(first), isA<RenderersChanged>());
    expect(requests.single.uri.path, '/api/v1/events');
    expect(requests.single.headers.value('authorization'), 'Bearer secret');
    expect(received, ['hello']);
    await socket.close();
  });

  test('sends nothing to a server with another certificate', () async {
    final (server, requests, _) = await _server();
    final client = OffscreenApiClient(
      baseUrl: 'https://127.0.0.1:${server.port}',
      certificate: ServerCertificate(fingerprint: '0' * 64, pem: ''),
      token: 'secret',
    );

    await expectLater(client.connectEvents(), throwsA(isA<Exception>()));

    expect(requests, isEmpty);
  });

  test('reads the tracks and the queue', () {
    final renderers =
        CoreEvent.tryParse(
              '{"type":"renderers","payload":{"renderers":[{"id":"a","name":"TV",'
              '"state":{"status":"playing","audioTracks":[{"id":"1","language":"fre"}],'
              '"subtitleTracks":[],"audioTrack":"1"},'
              '"queue":[{"id":"q","item":{"movieId":3,"title":"Sintel"}},'
              '{"id":"r","item":{"later":true}}]}]}}',
            )!
            as RenderersChanged;

    final renderer = renderers.renderers.single;
    expect(renderer.state.audioTracks, [
      const MediaTrack('1', language: 'fre'),
    ]);
    expect(renderer.queue.single.item.movieId, 3);

    final changed =
        CoreEvent.tryParse(
              '{"type":"queue.changed","payload":{"rendererId":"a","items":[]}}',
            )!
            as QueueChanged;
    expect(changed.items, isEmpty);
  });

  test('uploads music with its name', () async {
    late http.Request sent;
    final client = OffscreenApiClient(
      baseUrl: 'http://localhost:9090',
      httpClient: MockClient((request) async {
        sent = request;
        return http.Response('{"id":"a","name":"My song.mp3","size":3}', 201);
      }),
    );

    final media = await client.sendMedia(
      'My song.mp3',
      Stream.value([1, 2, 3]),
      3,
    );

    expect(media.id, 'a');
    expect(sent.url.queryParameters['name'], 'My song.mp3');
    expect(sent.bodyBytes, [1, 2, 3]);
  });

  test('says why a command was not delivered', () async {
    Future<RemoteFailure?> send(Future<http.Response> Function() answer) async {
      final client = OffscreenApiClient(
        baseUrl: 'http://localhost:9090',
        httpClient: MockClient((request) => answer()),
      );
      try {
        await client.sendCommand('tv', const PlayCommand());
        return null;
      } on RemoteException catch (exception) {
        return exception.failure;
      }
    }

    expect(await send(() async => http.Response('', 202)), isNull);
    expect(
      await send(() async => http.Response('{"error":"noRenderer"}', 404)),
      RemoteFailure.noRenderer,
    );
    expect(
      await send(() async => http.Response('', 500)),
      RemoteFailure.unknown,
    );
    expect(
      await send(() async => throw http.ClientException('reset')),
      RemoteFailure.unreachable,
    );
  });
}
