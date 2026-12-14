import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offscreen_player/offscreen_player.dart';

/// Answers as the core does, which lets the player seek.
Future<void> serveWithRanges(HttpRequest request, File media) async {
  final length = media.lengthSync();
  final range = RegExp(r'bytes=(\d+)-(\d*)')
      .firstMatch(request.headers.value('range') ?? '');
  final from = int.parse(range?.group(1) ?? '0');
  final end = range?.group(2) ?? '';
  final to = end.isEmpty ? length - 1 : int.parse(end);
  final response = request.response
    ..statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent
    ..contentLength = to - from + 1
    ..headers.set('accept-ranges', 'bytes');
  if (range != null) {
    response.headers.set('content-range', 'bytes $from-$to/$length');
  }
  try {
    await response.addStream(media.openRead(from, to + 1));
    await response.close();
  } on Exception {
    // The player drops a request when it seeks.
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKitPlayer.ensureInitialized();

  for (final name in ['sample.mp4', 'sample.mkv', 'sample.webm']) {
    testWidgets('plays $name', (tester) async {
      final player = MediaKitPlayer();
      addTearDown(player.dispose);
      final media = Uri.file(
        File('integration_test/media/$name').absolute.path,
      );

      await tester.runAsync(() async {
        final playing = player.stateChanges
            .firstWhere(
              (state) =>
                  state.error != null ||
                  state.position >= const Duration(milliseconds: 500),
            )
            .timeout(const Duration(seconds: 15));
        await player.open(media);
        final state = await playing;

        expect(state.error, isNull);
        expect(state.duration, greaterThan(const Duration(seconds: 2)));
      });
    });
  }

  // The key of this certificate belongs to the tests of offscreen_api.
  const certificate = '../../packages/offscreen_api/test/certificate';
  for (final (trusted, outcome) in [
    ('$certificate.pem', 'plays over HTTPS with the pinned certificate'),
    ('integration_test/other_certificate.pem', 'refuses another certificate'),
  ]) {
    testWidgets(outcome, (tester) async {
      final player = MediaKitPlayer();
      addTearDown(player.dispose);

      await tester.runAsync(() async {
        final sent = <String?>[];
        final server = await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          SecurityContext()
            ..useCertificateChain('$certificate.pem')
            ..usePrivateKey('$certificate.key'),
        );
        addTearDown(() => server.close(force: true));
        final media = File('integration_test/media/sample.mkv');
        server.listen((request) {
          sent.add(request.headers.value('authorization'));
          serveWithRanges(request, media);
        }, onError: (_) {});

        final outcome = player.stateChanges
            .firstWhere(
              (state) =>
                  state.error != null ||
                  state.position >= const Duration(milliseconds: 500),
            )
            .timeout(const Duration(seconds: 15));
        await player.open(
          Uri.parse('https://127.0.0.1:${server.port}/sample.mkv'),
          access: MediaAccess(
            headers: const {'authorization': 'Bearer token'},
            certificate: File(trusted).readAsStringSync(),
            certificateName: 'offscreen',
          ),
        );
        final state = await outcome;

        if (trusted.startsWith(certificate)) {
          expect(state.error, isNull);
          expect(sent, contains('Bearer token'));
        } else {
          expect(state.error, isNotNull);
          expect(sent, isEmpty);
        }
      });
    });
  }
}
