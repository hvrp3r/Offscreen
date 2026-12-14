import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_api/offscreen_api.dart';

// Alone in its file: the widget test binding of another one would fake HTTP.
void main() {
  group('pinned connection', () {
    late HttpServer server;

    var requests = 0;

    setUp(() async {
      requests = 0;
      server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        SecurityContext()
          ..useCertificateChain('test/certificate.pem')
          ..usePrivateKey('test/certificate.key'),
      );
      server.listen((request) {
        requests++;
        request.response
          ..write('{"status":"ok","version":"0.1.0","local":false}')
          ..close();
      });
    });

    tearDown(() => server.close(force: true));

    Uri address() => Uri.parse('https://127.0.0.1:${server.port}');

    test('reaches the server holding the certificate', () async {
      final certificate = await fetchServerCertificate(address());
      final client = OffscreenApiClient(
        baseUrl: '${address()}',
        certificate: certificate,
      );

      expect(certificate?.fingerprint, hasLength(64));
      expect(await client.checkHealth(), isNotNull);
      expect(requests, 1);
    });

    test('sends nothing to a server with another certificate', () async {
      final client = OffscreenApiClient(
        baseUrl: '${address()}',
        certificate: ServerCertificate(fingerprint: 'ab' * 32, pem: ''),
        token: 'secret',
      );

      expect(await client.checkHealth(), isNull);
      expect(requests, 0);
    });
  });
}
