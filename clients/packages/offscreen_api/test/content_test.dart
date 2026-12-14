import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';

OffscreenApiClient _client(Object body, {int status = 200, List<Uri>? asked}) =>
    OffscreenApiClient(
      baseUrl: 'http://localhost:9090',
      httpClient: MockClient((request) async {
        asked?.add(request.url);
        return http.Response.bytes(utf8.encode(jsonEncode(body)), status);
      }),
    );

Matcher _fails(ContentFailure failure) => throwsA(
  isA<ContentException>().having((e) => e.failure, 'failure', failure),
);

void main() {
  test('reads the versions of a film', () async {
    final client = _client({
      'id': 1,
      'title': 'Sintel',
      'posterUrl': 'https://archive.org/services/img/Sintel',
      'preferredVersionId': 3,
      'versions': [
        {
          'id': 3,
          'source': 'Films',
          'available': true,
          'file': {'id': 7, 'name': 'Sintel.mkv', 'size': 1500},
        },
        {
          'id': 4,
          'source': 'Free films',
          'available': false,
          'content': {
            'sourceId': 'org.example.films',
            'itemId': 'Sintel',
            'licenseName': 'CC BY 3.0',
            'credit': 'Blender Foundation',
          },
        },
      ],
    });

    final movie = (await client.getMovie(1))!;

    expect(movie.preferredVersionId, 3);
    expect(movie.posterUrl?.host, 'archive.org');
    expect(movie.versions.first.file?.name, 'Sintel.mkv');
    expect(movie.versions.last.available, isFalse);
    expect(movie.versions.last.content?.credit, 'Blender Foundation');
  });

  test('loads posters over https only', () {
    final movie = MovieSummary.fromJson({
      'id': 1,
      'title': 'Sintel',
      'posterUrl': 'file:///etc/passwd',
    });

    expect(movie.posterUrl, isNull);
  });

  test('records the version being played', () async {
    final asked = <Uri>[];

    await _client('', status: 204, asked: asked).markVersionUsed(1, 3);

    expect(
      asked.single.toString(),
      'http://localhost:9090/api/v1/library/movies/1/versions/3/used',
    );
  });

  test('only plays an https address', () async {
    final asked = <Uri>[];

    expect(
      await _client({
        'url': 'https://archive.org/a.mp4',
      }, asked: asked).resolveContent('org.example.films', 'a b'),
      Uri.parse('https://archive.org/a.mp4'),
    );
    expect(
      asked.single.toString(),
      'http://localhost:9090/api/v1/content/org.example.films'
      '/items/a%20b/media',
    );
    await expectLater(
      _client({'url': 'file:///etc/passwd'}).resolveContent('s', 'a'),
      _fails(ContentFailure.unknown),
    );
  });

  test('says why the source did not answer', () async {
    for (final (code, failure) in [
      ('sourceFailed', ContentFailure.unavailable),
      ('sourceStopped', ContentFailure.stopped),
      ('sourceInvalid', ContentFailure.unknown),
    ]) {
      await expectLater(
        _client({'error': code}, status: 502).resolveContent('s', 'a'),
        _fails(failure),
      );
    }
  });

  test('tells an absent core from an unexpected answer', () async {
    final absent = OffscreenApiClient(
      baseUrl: 'http://localhost:9090',
      httpClient: MockClient((_) async => throw http.ClientException('gone')),
    );

    await expectLater(
      absent.resolveContent('s', 'a'),
      _fails(ContentFailure.coreUnreachable),
    );
    await expectLater(
      _client(['another', 'shape']).resolveContent('s', 'a'),
      _fails(ContentFailure.unknown),
    );
  });
}
