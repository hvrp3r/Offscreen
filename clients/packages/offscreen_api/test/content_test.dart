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
  test('reads a page of films with their license', () async {
    final asked = <Uri>[];
    final client = _client({
      'items': [
        {
          'id': 'sintel',
          'title': 'Sintel',
          'license': {'name': 'CC BY 3.0', 'url': 'https://example.org/by'},
          'year': 2010,
          'credit': 'Blender Foundation',
          'posterUrl': 'https://archive.org/services/img/Sintel',
        },
      ],
      'nextCursor': '2',
    }, asked: asked);

    final page = await client.getContentItems(
      'org.example.films',
      'open movies',
      cursor: 'a&b',
    );

    expect(
      asked.single.toString(),
      'http://localhost:9090/api/v1/content/org.example.films'
      '/collections/open%20movies/items?cursor=a%26b',
    );
    expect(page.nextCursor, '2');
    final film = page.items.single;
    expect(film.licenseName, 'CC BY 3.0');
    expect(film.posterUrl?.host, 'archive.org');
  });

  test('only plays an https address', () async {
    expect(
      await _client({'url': 'https://archive.org/a.mp4'})
          .resolveContent('s', 'a'),
      Uri.parse('https://archive.org/a.mp4'),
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
        _client({'error': code}, status: 502).getContentSources(),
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
      absent.getContentSources(),
      _fails(ContentFailure.coreUnreachable),
    );
    await expectLater(
      _client({'another': 'shape'}).getContentSources(),
      _fails(ContentFailure.unknown),
    );
  });
}
