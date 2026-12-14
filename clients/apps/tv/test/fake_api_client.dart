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
  Map<String, dynamic>? seriesDetail,
  Map<String, dynamic>? albumDetail,
  List<Map<String, dynamic>> artists = const [],
  Map<String, dynamic>? artistDetail,
  List<Map<String, dynamic>> looseTracks = const [],
  EventConnector eventConnector = silentEvents,
}) {
  http.Response found(Object? body) => body == null
      ? http.Response('Not found', 404)
      : http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

  final client = http_testing.MockClient((request) async {
    final path = request.url.path;
    if (path.endsWith('/library/movies')) {
      return http.Response(jsonEncode(movies), 200);
    }
    if (RegExp(r'/library/movies/\d+$').hasMatch(path)) {
      return found(movieDetail);
    }
    if (RegExp(r'/library/series/\d+$').hasMatch(path)) {
      return found(seriesDetail);
    }
    if (RegExp(r'/library/albums/\d+$').hasMatch(path)) {
      return found(albumDetail);
    }
    if (RegExp(r'/library/artists/\d+$').hasMatch(path)) {
      return found(artistDetail);
    }
    if (path.endsWith('/library/artists')) return found(artists);
    if (path.endsWith('/library/loose-tracks')) return found(looseTracks);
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

const sampleSeriesDetail = {
  'id': 1,
  'title': 'Caminandes',
  'year': null,
  'seasons': [
    {
      'number': 1,
      'episodes': [
        {'id': 11, 'number': 1, 'title': 'Llama Drama', 'fileId': 101},
        {'id': 12, 'number': 2, 'title': 'Gran Dillama', 'fileId': 102},
      ],
    },
    {
      'number': 2,
      'episodes': [
        {'id': 21, 'number': 1, 'title': null, 'fileId': 201},
      ],
    },
    {
      'number': 0,
      'episodes': [
        {'id': 31, 'number': 1, 'title': 'Making of', 'fileId': 301},
      ],
    },
  ],
};

const sampleTracks = [
  {
    'id': 1,
    'title': 'Aria',
    'fileId': 501,
    'discNumber': 1,
    'trackNumber': 1,
    'artist': 'Kimiko Ishizaka',
    'album': 'Goldberg',
  },
  {
    'id': 2,
    'title': 'Variatio 1',
    'fileId': 502,
    'discNumber': 1,
    'trackNumber': 2,
    'artist': 'Kimiko Ishizaka',
    'album': 'Goldberg',
  },
  {
    'id': 3,
    'title': 'Variatio 2',
    'fileId': 503,
    'discNumber': 1,
    'trackNumber': 3,
    'artist': 'Kimiko Ishizaka',
    'album': 'Goldberg',
  },
];

const sampleAlbumDetail = {
  'id': 1,
  'title': 'Goldberg',
  'year': null,
  'artist': 'Kimiko Ishizaka',
  'tracks': sampleTracks,
};
