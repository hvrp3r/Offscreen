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
        '192.168.1.10': 'https://192.168.1.10:8421',
        ' nas.local/ ': 'https://nas.local:8421',
        'nas:9000': 'https://nas:9000',
        'http://nas': 'http://nas:8420',
        'http://nas:80': 'http://nas',
        'https://media.example.org': 'https://media.example.org:8421',
        'https://media.example.org:443': 'https://media.example.org',
        '[fd00::1]': 'https://[fd00::1]:8421',
        '[fd00::1]:9000': 'https://[fd00::1]:9000',
        'localhost': 'http://localhost:8420',
        '127.0.0.1': 'http://127.0.0.1:8420',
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

  test('a token only travels on a pinned connection', () async {
    final sent = <String?>[];
    OffscreenApiClient client(ServerCertificate? certificate) =>
        OffscreenApiClient(
          baseUrl: 'https://nas:8421',
          certificate: certificate,
          token: 'secret',
          httpClient: MockClient((request) async {
            sent.add(request.headers['authorization']);
            return http.Response('[]', 200);
          }),
        );

    await client(null).getMovies();
    await client(
      ServerCertificate(fingerprint: 'ab' * 32, pem: ''),
    ).getMovies();

    expect(sent, [null, 'Bearer secret']);
  });

  group('PairingLink', () {
    final fingerprint = 'ab' * 32;
    String link({String? host = '192.168.1.10', String code = '012345'}) =>
        'offscreen://pair?name=Living%20room&port=8421&fp=$fingerprint'
        '&code=$code${host == null ? '' : '&host=$host&host=10.0.0.2'}';

    test('reads what the QR code of a server contains', () {
      final parsed = PairingLink.tryParse(link())!;

      expect(parsed.name, 'Living room');
      expect(parsed.hosts, ['192.168.1.10', '10.0.0.2']);
      expect(parsed.port, 8421);
      expect(parsed.fingerprint, fingerprint);
      expect(parsed.code, '012345');
    });

    test('refuses anything else', () {
      for (final text in [
        '/',
        'https://example.org/pair',
        link(host: null),
        link(host: 'nas/evil'),
        link(code: '12345'),
        link().replaceFirst(fingerprint, 'abcd'),
        link().replaceFirst('port=8421', 'port=0'),
      ]) {
        expect(PairingLink.tryParse(text), isNull, reason: text);
      }
    });
  });
}
