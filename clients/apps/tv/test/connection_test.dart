import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_events.dart';
import 'fake_api_client.dart';
import 'fake_player.dart';

String _fingerprint(String host) => host.codeUnitAt(0).toRadixString(16) * 32;

ServerCertificate _certificate(String host) =>
    ServerCertificate(fingerprint: _fingerprint(host), pem: 'pem of $host');

/// The cores of this computer and of the network, and what is kept of them.
class FakeSetup implements CoreChoiceStore {
  CoreChoice? choice;
  bool sharing = false;

  /// Already paired with the servers the tests connect to.
  final pairings = <String, Pairing>{
    for (final host in ['nas', 'attic'])
      _fingerprint(host): Pairing(
        certificate: _certificate(host),
        token: 'token-$host',
      ),
  };

  /// Whether each reachable host sees the client as local.
  final hosts = <String, bool>{};
  final processes = <FakeCoreProcess>[];
  bool bundled = true;

  /// Makes the library fail while the health check still answers.
  bool libraryDown = false;

  String? pairingCode;
  final found = <DiscoveredServer>[];
  final devices = <Map<String, Object?>>[];

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;

  @override
  Future<bool> readSharing() async => sharing;

  @override
  Future<void> writeSharing(bool shared) async => sharing = shared;

  @override
  Future<Pairing?> readPairing(String fingerprint) async =>
      pairings[fingerprint];

  @override
  Future<void> writePairing(Pairing pairing) async =>
      pairings[pairing.certificate.fingerprint] = pairing;

  bool get _shared => processes.isNotEmpty && processes.last.shared;

  Map<String, Object?> get _pairingStatus => {
    'shared': _shared,
    'port': 8421,
    'addresses': ['192.168.1.10'],
    'securityCode': '57E0 A670 E445 DAF6',
    'code': pairingCode == null
        ? null
        : {
            'code': pairingCode,
            'expiresInSeconds': 120,
            'link': 'offscreen://pair',
            'qr': ['101', '010', '101'],
          },
  };

  OffscreenApiClient client({
    required String baseUrl,
    ServerCertificate? certificate,
    String? token,
  }) => OffscreenApiClient(
    baseUrl: baseUrl,
    certificate: certificate,
    token: token,
    eventConnector: silentEvents,
    httpClient: MockClient((request) async {
      final host = request.url.host;
      final local = hosts[host];
      if (local == null) throw http.ClientException('refused');
      final authorized =
          local || request.headers['authorization'] == 'Bearer token-$host';
      final path = request.url.path.replaceFirst('/api/v1/', '');
      if (libraryDown && path.startsWith('library/')) {
        throw http.ClientException('reset');
      }
      if (path == 'pairing' && request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return body['code'] == '123456'
            ? http.Response('{"token":"token-$host"}', 201)
            : http.Response('{"error":"wrongCode"}', 403);
      }
      if (path == 'pairing/code') {
        pairingCode = request.method == 'POST' ? '482913' : null;
      }
      if (request.method == 'DELETE' && path.startsWith('devices/')) {
        devices.removeWhere((d) => path == 'devices/${d['id']}');
      }
      final body = switch (path) {
        'health' => {
          'status': 'ok',
          'version': '0.1.0',
          'local': local,
          'authorized': authorized,
          'name': 'Attic',
        },
        'pairing' || 'pairing/code' => _pairingStatus,
        'devices' => devices,
        'library/recent' => [sampleRecent.first],
        'library/movies' => sampleMovies,
        'library/movies/1' => sampleMovieDetail,
        'sources' => [
          {'id': 1, 'name': 'NAS', 'kind': 'smb', 'uri': 'smb://nas/films'},
        ],
        _ => <Object>[],
      };
      return http.Response(jsonEncode(body), 200);
    }),
  );

  CoreController controller() => CoreController(
    store: this,
    clientFor: client,
    discover: () async => found,
    certificateOf: (address) async =>
        hosts.containsKey(address.host) ? _certificate(address.host) : null,
    localCore: LocalCore(
      client: client(baseUrl: localCoreAddress),
      launcher: bundled
          ? ({required bool shared}) async {
              hosts['localhost'] = true;
              final process = FakeCoreProcess(
                shared: shared,
                onStop: () => hosts.remove('localhost'),
              );
              processes.add(process);
              return process;
            }
          : null,
    ),
  );
}

class FakeCoreProcess implements CoreProcess {
  FakeCoreProcess({required this.shared, required this.onStop});

  final bool shared;
  final VoidCallback onStop;
  final _exit = Completer<void>();
  bool stopped = false;

  @override
  Future<void> get exited => _exit.future;

  @override
  Future<void> stop() async {
    stopped = true;
    onStop();
    _exit.complete();
  }
}

Future<void> _pump(WidgetTester tester, FakeSetup setup) async {
  await tester.pumpWidget(OffscreenTvApp(controller: setup.controller()));
  await tester.pumpAndSettle();
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

Future<void> _connectTo(WidgetTester tester, String address) async {
  await tester.enterText(find.byType(TextField), address);
  await _select(tester, 'Connect');
}

bool _focused(WidgetTester tester, String text) =>
    Focus.of(tester.element(find.text(text))).hasPrimaryFocus;

final _nas = CoreChoice.network(
  Uri.parse('https://nas:8421'),
  fingerprint: _fingerprint('nas'),
);

void main() {
  testWidgets('the first launch asks where the library is', (tester) async {
    final setup = FakeSetup();

    await _pump(tester, setup);

    expect(find.text('Where is your library?'), findsOneWidget);
    expect(_focused(tester, 'This computer'), isTrue);
    expect(setup.processes, isEmpty);
  });

  testWidgets('choosing this computer starts its core and saves it', (
    tester,
  ) async {
    final setup = FakeSetup();
    await _pump(tester, setup);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(setup.choice, const CoreChoice.thisComputer());
    expect(setup.processes, hasLength(1));
    expect(_focused(tester, 'Home'), isTrue);
  });

  testWidgets('closing the app stops the core it started', (tester) async {
    final setup = FakeSetup()..choice = const CoreChoice.thisComputer();
    await _pump(tester, setup);

    final response = await tester.binding.handleRequestAppExit();

    expect(response, AppExitResponse.exit);
    expect(setup.processes.single.stopped, isTrue);
  });

  testWidgets('a server address is checked before being saved', (tester) async {
    final setup = FakeSetup();
    await _pump(tester, setup);
    await _select(tester, 'A server on the network');

    await _connectTo(tester, 'not a server');
    expect(find.text('This address is not valid.'), findsOneWidget);

    await _connectTo(tester, 'nas');
    expect(
      find.text('No Offscreen server answers at this address.'),
      findsOneWidget,
    );
    expect(setup.choice, isNull);

    setup.hosts['nas'] = false;
    await _connectTo(tester, 'nas');

    expect(setup.choice, _nas);
    expect(setup.processes, isEmpty);
    expect(_focused(tester, 'Home'), isTrue);
  });

  testWidgets('an unreachable server can be retried', (tester) async {
    final setup = FakeSetup()..choice = _nas;
    await _pump(tester, setup);

    expect(
      find.text('The server https://nas:8421 cannot be reached.'),
      findsOneWidget,
    );
    expect(_focused(tester, 'Retry'), isTrue);

    setup.hosts['nas'] = false;
    await _press(tester, LogicalKeyboardKey.enter);

    expect(_focused(tester, 'Home'), isTrue);
  });

  testWidgets('a failed core of this computer leaves another choice', (
    tester,
  ) async {
    final setup = FakeSetup()
      ..choice = const CoreChoice.thisComputer()
      ..bundled = false;
    await _pump(tester, setup);
    expect(
      find.text('The server on this computer is not responding.'),
      findsOneWidget,
    );

    setup.hosts['nas'] = false;
    await _select(tester, 'Change server');
    await _select(tester, 'A server on the network');
    await _connectTo(tester, 'nas');

    expect(setup.choice, _nas);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('the settings change the server', (tester) async {
    final setup = FakeSetup()
      ..choice = const CoreChoice.thisComputer()
      ..hosts['nas'] = false;
    await _pump(tester, setup);
    await _select(tester, 'Settings');
    expect(find.text('This computer'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(tester, 'Change server'), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);
    await _select(tester, 'A server on the network');
    await _connectTo(tester, 'nas');

    expect(setup.choice, _nas);
    expect(setup.processes.single.stopped, isTrue);
    expect(find.text('Where is your library?'), findsNothing);
    expect(_focused(tester, 'Home'), isTrue);
  });

  testWidgets('leaving the choice keeps the current server', (tester) async {
    final setup = FakeSetup()..choice = const CoreChoice.thisComputer();
    await _pump(tester, setup);
    await _select(tester, 'Settings');
    await _select(tester, 'Change server');

    await _press(tester, LogicalKeyboardKey.escape);

    expect(find.text('Where is your library?'), findsNothing);
    expect(setup.processes.single.stopped, isFalse);
  });

  testWidgets('a library that cannot be fetched is not shown as empty', (
    tester,
  ) async {
    final setup = FakeSetup()
      ..choice = _nas
      ..hosts['nas'] = false
      ..libraryDown = true;
    await _pump(tester, setup);
    expect(find.text('The server cannot be reached.'), findsOneWidget);
    expect(find.text('Add a source to get started.'), findsNothing);

    await _select(tester, 'Library');
    expect(find.text('The server cannot be reached.'), findsOneWidget);
    await _select(tester, 'Series');
    expect(find.text('No Series in your library yet.'), findsNothing);

    setup.libraryDown = false;
    await _select(tester, 'Retry');

    expect(find.text('The server cannot be reached.'), findsNothing);
  });

  testWidgets('retrying a server that is gone says so', (tester) async {
    final setup = FakeSetup()
      ..choice = _nas
      ..hosts['nas'] = false
      ..libraryDown = true;
    await _pump(tester, setup);
    setup.hosts.clear();

    await _select(tester, 'Retry');

    expect(
      find.text('The server https://nas:8421 cannot be reached.'),
      findsOneWidget,
    );
  });

  testWidgets('a paired device manages sources and plays', (tester) async {
    final setup = FakeSetup()
      ..choice = _nas
      ..hosts['nas'] = false;
    final player = FakePlayer();
    await tester.pumpWidget(
      OffscreenTvApp(
        controller: setup.controller(),
        playerFactory: () => player,
      ),
    );
    await tester.pumpAndSettle();
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);

    await _select(tester, 'Films');

    expect(player.calls.single, 'open https://nas:8421/api/v1/stream/7');
    expect(player.access?.headers, {'authorization': 'Bearer token-nas'});
    expect(player.access?.certificate, 'pem of nas');
    expect(player.access?.certificateName, 'offscreen');

    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.escape);
    await _select(tester, 'Sources');
    expect(find.text('Add folder'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
    await _select(tester, 'Settings');
    expect(find.text('Devices'), findsNothing);
  });

  testWidgets('a server of the network is chosen without typing', (
    tester,
  ) async {
    final setup = FakeSetup()
      ..hosts['nas'] = false
      ..found.add(
        DiscoveredServer(
          id: '1',
          name: 'Attic',
          fingerprint: _fingerprint('nas'),
          hosts: const ['unreachable', 'nas'],
          port: 8421,
        ),
      );
    await _pump(tester, setup);
    await _select(tester, 'A server on the network');

    await _select(tester, 'Attic  ·  unreachable');

    expect(setup.choice, _nas);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a new server is paired with its code', (tester) async {
    final setup = FakeSetup()
      ..pairings.clear()
      ..hosts['nas'] = false;
    await _pump(tester, setup);
    await _select(tester, 'A server on the network');
    await _connectTo(tester, 'nas');

    expect(find.text('Pair with Attic'), findsOneWidget);
    expect(find.text('Security code: 6E6E 6E6E 6E6E 6E6E'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '000000');
    await _select(tester, 'Pair');
    expect(find.text('Wrong code.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '123456');
    await _select(tester, 'Pair');

    expect(setup.choice, _nas);
    expect(setup.pairings[_fingerprint('nas')]?.token, 'token-nas');
    expect(_focused(tester, 'Home'), isTrue);
  });

  testWidgets('devices are let in, paired and revoked from the TV', (
    tester,
  ) async {
    final setup = FakeSetup()..choice = const CoreChoice.thisComputer();
    await _pump(tester, setup);
    await _select(tester, 'Settings');
    await _select(tester, 'Devices');
    expect(find.text('Pair a device'), findsNothing);
    expect(find.text('No device is paired.'), findsOneWidget);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(setup.sharing, isTrue);
    expect(setup.processes.last.shared, isTrue);
    await _select(tester, 'Pair a device');
    expect(find.text('482913'), findsOneWidget);
    expect(find.text('Address: 192.168.1.10:8421'), findsOneWidget);
    expect(find.text('Security code: 57E0 A670 E445 DAF6'), findsOneWidget);
    expect(find.byType(QrCode), findsOneWidget);

    setup.pairingCode = null;
    setup.devices.add({
      'id': 'a',
      'name': 'Phone',
      'platform': 'android',
      'pairedAt': '2026-12-14T10:00:00Z',
    });
    await tester.pump(DevicesScreen.refreshInterval);
    await tester.pumpAndSettle();

    expect(find.text('Phone is paired.'), findsOneWidget);
    expect(find.text('482913'), findsNothing);
    expect(find.text('Phone  ·  android'), findsOneWidget);

    await _select(tester, 'Revoke');
    expect(setup.devices, hasLength(1));
    await _select(tester, 'Press again to revoke');

    expect(setup.devices, isEmpty);
    expect(find.text('No device is paired.'), findsOneWidget);
    expect(find.text('Phone is paired.'), findsNothing);
  });

  testWidgets('connecting does not take the keyboard from a playing media', (
    tester,
  ) async {
    final setup = FakeSetup()..choice = const CoreChoice.thisComputer();
    final player = FakePlayer();
    await tester.pumpWidget(
      OffscreenTvApp(
        controller: setup.controller(),
        initialMedia: Uri.parse('https://example.org/movie.mkv'),
        playerFactory: () => player,
      ),
    );
    await tester.pumpAndSettle();

    await _press(tester, LogicalKeyboardKey.space);
    expect(player.calls, contains('playOrPause'));

    await _press(tester, LogicalKeyboardKey.escape);
    await _press(tester, LogicalKeyboardKey.arrowDown);

    expect(_focused(tester, 'Library'), isTrue);
  });

  testWidgets('the screens are translated', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final setup = FakeSetup()
      ..choice = const CoreChoice.thisComputer()
      ..bundled = false;

    await _pump(tester, setup);

    expect(
      find.text('Le serveur de cet ordinateur ne répond pas.'),
      findsOneWidget,
    );
    expect(find.text('Changer de serveur'), findsOneWidget);
  });
}
