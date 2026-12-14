import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';

OffscreenApiClient _client(Future<http.Response> Function() answer) =>
    OffscreenApiClient(
      baseUrl: 'http://nas:8420',
      httpClient: MockClient((_) => answer()),
    );

void main() {
  group('parseServerAddress', () {
    test('completes what is typed', () {
      const addresses = {
        '192.168.1.10': 'http://192.168.1.10:8420',
        ' nas.local/ ': 'http://nas.local:8420',
        'nas:9000': 'http://nas:9000',
        'http://nas': 'http://nas:8420',
        'http://nas:80': 'http://nas',
        'https://media.example.org': 'https://media.example.org',
        '[fd00::1]': 'http://[fd00::1]:8420',
        '[fd00::1]:9000': 'http://[fd00::1]:9000',
      };

      for (final MapEntry(key: typed, value: address) in addresses.entries) {
        expect('${parseServerAddress(typed)}', address, reason: typed);
      }
    });

    test('refuses what is not a server', () {
      const addresses = [
        '',
        '   ',
        'my nas',
        'ftp://nas',
        'http://',
        'user:password@nas',
        'nas/media',
        'nas?x=1',
        'fd00::1',
      ];

      for (final typed in addresses) {
        expect(parseServerAddress(typed), isNull, reason: typed);
      }
    });
  });

  group('checkHealth', () {
    test('reads whether the client is local', () async {
      final health = await _client(
        () async => http.Response(
          '{"status":"ok","version":"0.1.0","local":false}',
          200,
        ),
      ).checkHealth();

      expect(health?.version, '0.1.0');
      expect(health?.local, isFalse);
    });

    test('rejects anything but an Offscreen core', () async {
      final answers = <Future<http.Response> Function()>[
        () async => http.Response('<html></html>', 200),
        () async => http.Response('[]', 200),
        () async => http.Response('{"status":"ok"}', 404),
        () async => throw http.ClientException('refused'),
      ];

      for (final answer in answers) {
        expect(await _client(answer).checkHealth(), isNull);
      }
    });

    testWidgets('gives up on a server that does not answer', (tester) async {
      final health = _client(
        () => Future.delayed(
          const Duration(minutes: 1),
          () => http.Response('', 200),
        ),
      ).checkHealth();

      await tester.pump(const Duration(minutes: 1));

      expect(await health, isNull);
    });
  });

  test('a library that cannot be fetched is not an empty one', () async {
    final client = _client(() async => throw http.ClientException('refused'));

    await expectLater(
      client.getMovies(),
      throwsA(isA<CoreUnavailableException>()),
    );
  });

  test('a refused change says it is reserved to the server', () async {
    final client = _client(
      () async => http.Response('{"error":"forbidden"}', 403),
    );

    await expectLater(
      client.removeSource(1),
      throwsA(
        isA<SourceException>().having(
          (e) => e.failure,
          'failure',
          SourceFailure.forbidden,
        ),
      ),
    );
  });
}
