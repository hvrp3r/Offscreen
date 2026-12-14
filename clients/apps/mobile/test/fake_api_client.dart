import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:offscreen_api/offscreen_api.dart';

OffscreenApiClient fakeApiClient({
  List<Map<String, dynamic>> movies = const [],
  List<Map<String, dynamic>> series = const [],
  List<Map<String, dynamic>> albums = const [],
  List<Map<String, dynamic>> recent = const [],
  Map<String, dynamic>? movieDetail,
  FakeCore? core,
}) {
  final fake = core ?? FakeCore();
  final client = http_testing.MockClient((request) async {
    final path = request.url.path;
    if (path.contains('/renderers/')) return fake.answer(request);
    if (path.endsWith('/shared-media')) return fake.receive(request);
    if (path.endsWith('/library/movies')) {
      return http.Response(jsonEncode(movies), 200);
    }
    if (RegExp(r'/library/movies/\d+$').hasMatch(path)) {
      if (movieDetail == null) return http.Response('Not found', 404);
      return http.Response(jsonEncode(movieDetail), 200);
    }
    if (path.endsWith('/library/series')) {
      return http.Response(jsonEncode(series), 200);
    }
    if (path.endsWith('/library/albums')) {
      return http.Response(jsonEncode(albums), 200);
    }
    if (path.endsWith('/library/recent')) {
      return http.Response(jsonEncode(recent), 200);
    }
    return http.Response('Not found', 404);
  });
  return OffscreenApiClient(
    baseUrl: 'http://localhost:9090',
    httpClient: client,
    eventConnector: (url, headers, certificate) async => fake.open(),
  );
}

/// The players of a core: what it tells the app and what the app asks of them.
class FakeCore {
  FakeCore({this.renderers = const []});

  final List<Map<String, dynamic>> renderers;

  /// The bodies of the commands received, with the id of the player.
  final commands = <(String, Map<String, dynamic>)>[];

  /// The answer to commands.
  int commandStatus = 202;

  /// What was asked of the queues, as "METHOD path body".
  final queueRequests = <String>[];

  /// The files received, with their names.
  final uploads = <(String, List<int>)>[];

  int uploadStatus = 201;

  FakeEventSocket? socket;

  FakeEventSocket open() {
    final opened = FakeEventSocket();
    socket = opened;
    opened.emit('renderers', {'renderers': renderers});
    return opened;
  }

  http.Response receive(http.Request request) {
    final name = request.url.queryParameters['name']!;
    uploads.add((name, request.bodyBytes));
    return http.Response(
      jsonEncode({
        'id': 'sent',
        'name': name,
        'size': request.bodyBytes.length,
      }),
      uploadStatus,
    );
  }

  http.Response answer(http.Request request) {
    if (!request.url.path.endsWith('/commands')) {
      final path = request.url.path.split('/renderers/').last;
      queueRequests.add('${request.method} $path ${request.body}'.trim());
      return http.Response('', commandStatus);
    }
    final id = request.url.pathSegments[request.url.pathSegments.length - 2];
    commands.add((id, jsonDecode(request.body) as Map<String, dynamic>));
    return http.Response('', commandStatus);
  }
}

class FakeEventSocket implements EventSocket {
  final _messages = StreamController<String>();

  final sent = <String>[];
  bool closed = false;

  void emit(String type, Map<String, dynamic> payload) =>
      _messages.add(jsonEncode({'type': type, 'payload': payload}));

  /// As when the server goes away.
  void drop() => unawaited(_messages.close());

  @override
  Stream<String> get messages => _messages.stream;

  @override
  void send(String message) => sent.add(message);

  @override
  Future<void> close() async => closed = true;
}

Map<String, dynamic> sampleRenderer({
  String id = 'tv',
  String name = 'Living room TV',
  String status = 'playing',
  String? title = 'Sintel',
  int positionMs = 61000,
  int durationMs = 888000,
  double volume = 80,
  List<Map<String, dynamic>> audioTracks = const [],
  List<Map<String, dynamic>> subtitleTracks = const [],
  String? audioTrack,
  String? subtitleTrack,
  List<Map<String, dynamic>> queue = const [],
}) => {
  'id': id,
  'name': name,
  'state': {
    'status': status,
    'title': ?title,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'volume': volume,
    'audioTracks': audioTracks,
    'subtitleTracks': subtitleTracks,
    'audioTrack': ?audioTrack,
    'subtitleTrack': ?subtitleTrack,
  },
  'queue': queue,
};

const sampleMovies = [
  {
    'id': 1,
    'title': 'Big Buck Bunny',
    'year': 2008,
    'posterPath': null,
    'runtimeMinutes': 10,
  },
  {
    'id': 2,
    'title': 'Sintel',
    'year': 2010,
    'posterPath': null,
    'runtimeMinutes': 15,
  },
];

const sampleMovieDetail = {
  'id': 1,
  'title': 'Big Buck Bunny',
  'year': 2008,
  'runtimeMinutes': 10,
  'posterPath': null,
  'preferredVersionId': 3,
  'versions': [
    {
      'id': 3,
      'source': 'Films',
      'available': true,
      'file': {'id': 7, 'name': 'Big Buck Bunny (2008).mkv', 'size': 1000},
    },
  ],
};

const sampleSeries = [
  {'id': 1, 'title': 'Cosmos Laundromat', 'year': 2015, 'posterPath': null},
];

const sampleAlbums = [
  {'id': 1, 'title': 'Blender OST', 'year': 2020, 'coverPath': null},
];

const sampleRecent = [
  {
    'kind': 'movie',
    'id': 1,
    'title': 'Big Buck Bunny',
    'year': 2008,
    'addedAt': '2026-12-10T12:00:00',
  },
  {
    'kind': 'series',
    'id': 1,
    'title': 'Cosmos Laundromat',
    'year': 2015,
    'addedAt': '2026-12-09T12:00:00',
  },
  {
    'kind': 'album',
    'id': 1,
    'title': 'Blender OST',
    'year': 2020,
    'addedAt': '2026-12-08T12:00:00',
  },
];
