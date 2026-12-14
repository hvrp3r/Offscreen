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
  const core = '../../packages/offscreen_api/test/certificate';
  const localhost = 'integration_test/localhost';

  Future<(int, List<String?>)> serve(String certificate) async {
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
    return (server.port, sent);
  }

  Future<PlaybackState> open(
    OffscreenPlayer player,
    String address, {
    MediaAccess? access,
  }) async {
    final outcome = player.stateChanges
        .firstWhere(
          (state) =>
              state.error != null ||
              state.position >= const Duration(milliseconds: 500),
        )
        .timeout(const Duration(seconds: 15));
    await player.open(Uri.parse(address), access: access);
    return outcome;
  }

  MediaAccess pinned(String certificate) => MediaAccess(
    headers: const {'authorization': 'Bearer token'},
    certificate: File(certificate).readAsStringSync(),
    certificateName: 'offscreen',
  );

  for (final (trusted, outcome) in [
    ('$core.pem', 'plays over HTTPS with the pinned certificate'),
    ('integration_test/other_certificate.pem', 'refuses another certificate'),
  ]) {
    testWidgets(outcome, (tester) async {
      final player = MediaKitPlayer();
      addTearDown(player.dispose);

      await tester.runAsync(() async {
        final (port, sent) = await serve(core);
        final state = await open(
          player,
          'https://127.0.0.1:$port/sample.mkv',
          access: pinned(trusted),
        );

        if (trusted.startsWith(core)) {
          expect(state.error, isNull);
          expect(sent, contains('Bearer token'));
        } else {
          expect(state.error, isNotNull);
          expect(sent, isEmpty);
        }
      });
    });
  }

  // A server that is not the core, such as the host of a free film. Without a
  // trusted certificate here, the authorities of the system apply.
  for (final (outcome, served, trusted, host) in [
    (
      'plays from a server with a trusted certificate',
      localhost,
      localhost,
      'localhost',
    ),
    ('refuses a self-signed certificate', localhost, null, 'localhost'),
    ('refuses the certificate of another name', core, core, 'localhost'),
    (
      'refuses a server named by an IP address',
      localhost,
      localhost,
      '127.0.0.1',
    ),
  ]) {
    testWidgets(outcome, (tester) async {
      final player = MediaKitPlayer(
        authorities: trusted == null ? null : File('$trusted.pem').absolute,
      );
      addTearDown(player.dispose);

      await tester.runAsync(() async {
        final (port, sent) = await serve(served);
        final state = await open(player, 'https://$host:$port/sample.mkv');

        if (outcome.startsWith('plays')) {
          expect(state.error, isNull);
          expect(sent, isNotEmpty);
        } else {
          expect(state.error, isNotNull);
          expect(sent, isEmpty);
        }
      });
    });
  }

  testWidgets('forgets the core before another server', (tester) async {
    final player = MediaKitPlayer(authorities: File('$localhost.pem').absolute);
    addTearDown(player.dispose);

    await tester.runAsync(() async {
      final (corePort, _) = await serve(core);
      final (port, sent) = await serve(localhost);
      await open(
        player,
        'https://127.0.0.1:$corePort/sample.mkv',
        access: pinned('$core.pem'),
      );
      final state = await open(player, 'https://localhost:$port/sample.mkv');

      expect(state.error, isNull);
      expect(sent, isNotEmpty);
      expect(sent, everyElement(isNull));
    });
  });
}
