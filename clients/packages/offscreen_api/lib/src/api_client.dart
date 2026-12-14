import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'catalog_models.dart';
import 'models.dart';
import 'pairing.dart';
import 'remote.dart';
import 'server_certificate.dart';

class OffscreenApiClient {
  OffscreenApiClient({
    required this.baseUrl,
    this.certificate,
    String? token,
    http.Client? httpClient,
    this.eventConnector = openEventSocket,
  }) : // A token only travels on a connection pinned to its server.
       token = certificate == null ? null : token {
    _http = _AuthorizedClient(
      httpClient ??
          (certificate == null
              ? http.Client()
              : pinnedHttpClient(certificate!.fingerprint)),
      this,
    );
  }

  final String baseUrl;

  /// The pinned certificate of a server reached over the network.
  final ServerCertificate? certificate;

  final String? token;

  final EventConnector eventConnector;

  /// Called when the server no longer accepts this client.
  void Function()? onUnpaired;

  late final http.Client _http;

  /// What a media player has to send to read a stream.
  Map<String, String> get authorizationHeaders =>
      token == null ? const {} : {'authorization': 'Bearer $token'};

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

  /// Records the version being played, preferred the next time.
  Future<void> markVersionUsed(int movieId, int versionId) async {
    try {
      await _http.post(
        Uri.parse(
          '$baseUrl/api/v1/library/movies/$movieId/versions/$versionId/used',
        ),
      );
    } on Exception {
      // Playback does not depend on it.
    }
  }

  Uri streamUrl(int fileId) => Uri.parse('$baseUrl/api/v1/stream/$fileId');

  Future<List<SeriesSummary>> getSeries() async {
    return _fetchList('$baseUrl/api/v1/library/series', SeriesSummary.fromJson);
  }

  Future<List<AlbumSummary>> getAlbums() async {
    return _fetchList('$baseUrl/api/v1/library/albums', AlbumSummary.fromJson);
  }

  Future<SeriesDetail> getSeriesDetail(int id) =>
      _fetch('$baseUrl/api/v1/library/series/$id', SeriesDetail.fromJson);

  Future<AlbumDetail> getAlbum(int id) =>
      _fetch('$baseUrl/api/v1/library/albums/$id', AlbumDetail.fromJson);

  Future<List<ArtistSummary>> getArtists() =>
      _fetchList('$baseUrl/api/v1/library/artists', ArtistSummary.fromJson);

  Future<ArtistDetail> getArtist(int id) =>
      _fetch('$baseUrl/api/v1/library/artists/$id', ArtistDetail.fromJson);

  /// The tracks of no album.
  Future<List<Track>> getLooseTracks() =>
      _fetchList('$baseUrl/api/v1/library/loose-tracks', Track.fromJson);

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

  /// The address to play an item of a content source from. It is always an
  /// https one.
  Future<Uri> resolveContent(String sourceId, String itemId) async {
    final http.Response response;
    try {
      response = await _http.get(
        Uri.parse(
          '$baseUrl/api/v1/content/${Uri.encodeComponent(sourceId)}'
          '/items/${Uri.encodeComponent(itemId)}/media',
        ),
      );
    } on Exception {
      throw const ContentException(ContentFailure.coreUnreachable);
    }

    try {
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        final url = Uri.parse(body['url'] as String);
        if (url.scheme == 'https') return url;
        throw const ContentException(ContentFailure.unknown);
      }
      throw ContentException(switch (body['error']) {
        'sourceFailed' => ContentFailure.unavailable,
        'sourceStopped' => ContentFailure.stopped,
        _ => ContentFailure.unknown,
      });
    } on ContentException {
      rethrow;
    } on Object {
      // An answer of another shape, from a core of another version.
      throw const ContentException(ContentFailure.unknown);
    }
  }

  /// Exchanges the code shown by the server for a token.
  Future<String> pair({
    required String code,
    required String name,
    required String platform,
  }) async {
    final http.Response response;
    try {
      response = await _post(Uri.parse('$baseUrl/api/v1/pairing'), {
        'code': code,
        'name': name,
        'platform': platform,
      });
    } on Exception {
      throw const PairingException(PairingFailure.unreachable);
    }

    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 201) return body['token'] as String;
      throw PairingException(switch (body['error']) {
        'wrongCode' => PairingFailure.wrongCode,
        'noCode' => PairingFailure.noCode,
        _ => PairingFailure.unknown,
      });
    } on FormatException {
      throw const PairingException(PairingFailure.unknown);
    }
  }

  Future<PairingStatus> getPairingStatus() => _manage(
    () => _http.get(Uri.parse('$baseUrl/api/v1/pairing')),
    PairingStatus.fromJson,
  );

  Future<PairingStatus> newPairingCode() => _manage(
    () => _http.post(Uri.parse('$baseUrl/api/v1/pairing/code')),
    PairingStatus.fromJson,
  );

  Future<void> cancelPairingCode() async {
    try {
      await _http.delete(Uri.parse('$baseUrl/api/v1/pairing/code'));
    } on Exception {
      // It expires on its own.
    }
  }

  Future<List<PairedDevice>> getDevices() =>
      _fetchList('$baseUrl/api/v1/devices', PairedDevice.fromJson);

  Future<void> removeDevice(String id) async {
    try {
      final response = await _http.delete(
        Uri.parse('$baseUrl/api/v1/devices/$id'),
      );
      if (response.statusCode >= 300 && response.statusCode != 404) {
        throw const CoreUnavailableException();
      }
    } on CoreUnavailableException {
      rethrow;
    } on Exception {
      throw const CoreUnavailableException();
    }
  }

  Future<T> _manage<T>(
    Future<http.Response> Function() send,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    try {
      final response = await send();
      if (response.statusCode != 200) throw const CoreUnavailableException();
      return fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    } on CoreUnavailableException {
      rethrow;
    } on Exception {
      throw const CoreUnavailableException();
    }
  }

  /// Opens the connection that carries playback states and commands.
  Future<EventSocket> connectEvents() {
    final base = Uri.parse('$baseUrl/api/v1/events');
    return eventConnector(
      base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws'),
      authorizationHeaders,
      certificate,
    );
  }

  Future<void> sendCommand(String rendererId, RendererCommand command) =>
      _remote(
        () => _post(_rendererUrl(rendererId, '/commands'), command.toJson()),
      );

  /// Adds an item after the ones waiting on a player.
  Future<void> addToQueue(String rendererId, PlayItem item) =>
      _remote(() => _post(_rendererUrl(rendererId, '/queue'), item.toJson()));

  /// [position] counts from 0.
  Future<void> moveInQueue(String rendererId, String entryId, int position) =>
      _remote(
        () => _post(
          _rendererUrl(
            rendererId,
            '/queue/${Uri.encodeComponent(entryId)}/move',
          ),
          {'position': position},
        ),
      );

  Future<void> removeFromQueue(String rendererId, String entryId) => _remote(
    () => _http.delete(
      _rendererUrl(rendererId, '/queue/${Uri.encodeComponent(entryId)}'),
    ),
  );

  Future<void> clearQueue(String rendererId) =>
      _remote(() => _http.delete(_rendererUrl(rendererId, '/queue')));

  /// Uploads a music file for a player to play.
  Future<SharedMedia> sendMedia(
    String name,
    Stream<List<int>> content,
    int length,
  ) async {
    final request = _UploadRequest(
      Uri.parse('$baseUrl/api/v1/shared-media')
          .replace(queryParameters: {'name': name}),
      content,
    )..contentLength = length;

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _http.send(request))
          .timeout(const Duration(minutes: 5));
    } on Exception {
      throw const RemoteException(RemoteFailure.unreachable);
    }
    if (response.statusCode != 201) {
      throw RemoteException(_remoteFailure(response));
    }
    try {
      final body =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      return SharedMedia(
        id: body['id'] as String,
        name: body['name'] as String,
      );
    } on Object {
      throw const RemoteException(RemoteFailure.unknown);
    }
  }

  Uri sharedMediaUrl(String id) =>
      Uri.parse('$baseUrl/api/v1/shared-media/${Uri.encodeComponent(id)}');

  Uri _rendererUrl(String rendererId, String path) => Uri.parse(
    '$baseUrl/api/v1/renderers/${Uri.encodeComponent(rendererId)}$path',
  );

  Future<void> _remote(Future<http.Response> Function() send) async {
    final http.Response response;
    try {
      response = await send().timeout(const Duration(seconds: 10));
    } on Exception {
      throw const RemoteException(RemoteFailure.unreachable);
    }
    if (response.statusCode >= 300) {
      throw RemoteException(_remoteFailure(response));
    }
  }

  static RemoteFailure _remoteFailure(http.Response response) {
    Object? code;
    try {
      code = (jsonDecode(response.body) as Map<String, dynamic>)['error'];
    } on Object {
      code = null;
    }
    return switch (code) {
      'noRenderer' => RemoteFailure.noRenderer,
      'unsupportedMedia' => RemoteFailure.unsupported,
      'tooLarge' => RemoteFailure.tooLarge,
      'queueFull' => RemoteFailure.queueFull,
      _ when response.statusCode == 413 => RemoteFailure.tooLarge,
      _ => RemoteFailure.unknown,
    };
  }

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
      _ => SourceFailure.unknown,
    };
  }

  Future<T> _fetch<T>(
    String url,
    T Function(Map<String, dynamic>) fromJson,
  ) async {
    try {
      final response = await _http.get(Uri.parse(url));
      if (response.statusCode != 200) throw const CoreUnavailableException();
      return fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } on CoreUnavailableException {
      rethrow;
    } on Object {
      throw const CoreUnavailableException();
    }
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

class _AuthorizedClient extends http.BaseClient {
  _AuthorizedClient(this._inner, this._api);

  final http.Client _inner;
  final OffscreenApiClient _api;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.headers.addAll(_api.authorizationHeaders);
    final response = await _inner.send(request);
    if (response.statusCode == 401) _api.onUnpaired?.call();
    return response;
  }

  @override
  void close() => _inner.close();
}

/// Sends a file as it is read, without holding it in memory.
class _UploadRequest extends http.BaseRequest {
  _UploadRequest(Uri url, this._content) : super('POST', url);

  final Stream<List<int>> _content;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_content);
  }
}
