import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class OffscreenApiClient {
  OffscreenApiClient({required this.baseUrl, http.Client? httpClient})
    : _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  /// Returns null if no Offscreen core answers.
  Future<ServerHealth?> checkHealth({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final response = await _http
          .get(Uri.parse('$baseUrl/api/v1/health'))
          .timeout(timeout);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      return body is Map<String, dynamic> && body['status'] == 'ok'
          ? ServerHealth.fromJson(body)
          : null;
    } on Exception {
      return null;
    }
  }

  Future<List<MovieSummary>> getMovies() async {
    return _fetchList('$baseUrl/api/v1/library/movies', MovieSummary.fromJson);
  }

  Future<MovieDetail?> getMovie(int id) async {
    try {
      final response = await _http.get(
        Uri.parse('$baseUrl/api/v1/library/movies/$id'),
      );
      if (response.statusCode != 200) return null;
      return MovieDetail.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    } on Exception {
      return null;
    }
  }

  Uri streamUrl(int fileId) => Uri.parse('$baseUrl/api/v1/stream/$fileId');

  Future<List<SeriesSummary>> getSeries() async {
    return _fetchList('$baseUrl/api/v1/library/series', SeriesSummary.fromJson);
  }

  Future<List<AlbumSummary>> getAlbums() async {
    return _fetchList('$baseUrl/api/v1/library/albums', AlbumSummary.fromJson);
  }

  Future<List<RecentItem>> getRecentlyAdded({int limit = 20}) async {
    return _fetchList(
      '$baseUrl/api/v1/library/recent?limit=$limit',
      RecentItem.fromJson,
    );
  }

  Future<List<MediaSource>> getSources() => _source(
    () => _http.get(_sourcesUrl()),
    (body) => (body as List<dynamic>)
        .map((e) => MediaSource.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<ShareList> listShares(String host, {SourceCredentials? credentials}) =>
      _source(
        () => _post(_sourcesUrl('/shares'), {
          'host': host,
          ...?credentials?.toJson(),
        }),
        (body) => ShareList.fromJson(body as Map<String, dynamic>),
      );

  Future<void> testSource({
    required String kind,
    required String uri,
    SourceCredentials? credentials,
  }) => _source(
    () => _post(_sourcesUrl('/test'), {
      'kind': kind,
      'uri': uri,
      ...?credentials?.toJson(),
    }),
    (_) {},
  );

  Future<void> addSource({
    required String name,
    required String kind,
    required String uri,
    SourceCredentials? credentials,
  }) => _source(
    () => _post(_sourcesUrl(), {
      'name': name,
      'kind': kind,
      'uri': uri,
      ...?credentials?.toJson(),
    }),
    (_) {},
  );

  Future<void> removeSource(int id) =>
      _source(() => _http.delete(_sourcesUrl('/$id')), (_) {});

  Future<ScanSummary> scanSource(int id) => _source(
    () => _http.post(_sourcesUrl('/$id/scan')),
    (body) => ScanSummary.fromJson(body as Map<String, dynamic>),
  );

  Uri _sourcesUrl([String path = '']) =>
      Uri.parse('$baseUrl/api/v1/sources$path');

  Future<http.Response> _post(Uri url, Map<String, dynamic> body) => _http.post(
    url,
    headers: {'content-type': 'application/json'},
    body: jsonEncode(body),
  );

  Future<T> _source<T>(
    Future<http.Response> Function() send,
    T Function(Object? body) parse,
  ) async {
    final http.Response response;
    try {
      response = await send();
    } on Exception {
      throw const SourceException(SourceFailure.coreUnreachable);
    }

    try {
      final body = response.body.isEmpty
          ? null
          : jsonDecode(utf8.decode(response.bodyBytes)) as Object?;
      if (response.statusCode >= 300) {
        throw SourceException(_failure(body));
      }
      return parse(body);
    } on FormatException {
      throw const SourceException(SourceFailure.unknown);
    }
  }

  static SourceFailure _failure(Object? body) {
    final code = body is Map<String, dynamic> ? body['error'] : null;
    return switch (code) {
      'invalidUri' => SourceFailure.invalidAddress,
      'unreachable' => SourceFailure.unreachable,
      'accessDenied' => SourceFailure.accessDenied,
      'notFound' => SourceFailure.notFound,
      'duplicate' => SourceFailure.duplicate,
      'forbidden' => SourceFailure.forbidden,
      _ => SourceFailure.unknown,
    };
  }

  Future<List<T>> _fetchList<T>(
    String url,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    try {
      final response = await _http.get(Uri.parse(url));
      if (response.statusCode != 200) throw const CoreUnavailableException();
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } on CoreUnavailableException {
      rethrow;
    } on Exception {
      throw const CoreUnavailableException();
    }
  }
}
