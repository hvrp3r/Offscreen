import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:offscreen_api/offscreen_api.dart';

import 'fake_events.dart';

OffscreenApiClient fakeApiClient({
  List<Map<String, dynamic>> movies = const [],
  List<Map<String, dynamic>> series = const [],
  List<Map<String, dynamic>> albums = const [],
  List<Map<String, dynamic>> recent = const [],
  Map<String, dynamic>? movieDetail,
  EventConnector eventConnector = silentEvents,
}) {
  final client = http_testing.MockClient((request) async {
    final path = request.url.path;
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
    eventConnector: eventConnector,
  );
}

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
