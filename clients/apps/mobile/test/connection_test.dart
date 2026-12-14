import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

String _fingerprint(String host) => host.codeUnitAt(0).toRadixString(16) * 32;

ServerCertificate _certificate(String host) =>
    ServerCertificate(fingerprint: _fingerprint(host), pem: 'pem of $host');

/// The servers of the network, and what the app keeps of them.
class FakeSetup implements CoreChoiceStore {
  CoreChoice? choice;
  final hosts = <String>{};
  final found = <DiscoveredServer>[];

  /// Already paired with the servers the tests connect to.
  final pairings = <String, Pairing>{
    for (final host in ['nas', 'attic'])
      _fingerprint(host): Pairing(
        certificate: _certificate(host),
        token: 'token-$host',
      ),
  };

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;

  @override
  Future<bool> readSharing() async => false;

  @override
  Future<void> writeSharing(bool shared) async {}

  @override
  Future<Pairing?> readPairing(String fingerprint) async =>
      pairings[fingerprint];

  @override
  Future<void> writePairing(Pairing pairing) async =>
      pairings[pairing.certificate.fingerprint] = pairing;

  CoreController controller() => CoreController(
    store: this,
    discover: () async => found,
    certificateOf: (address) async =>
        hosts.contains(address.host) ? _certificate(address.host) : null,
    clientFor: ({required baseUrl, certificate, token}) => OffscreenApiClient(
      baseUrl: baseUrl,
      certificate: certificate,
      token: token,
      eventConnector: (_, _, _) async => FakeEventSocket(),
      httpClient: MockClient((request) async {
        final host = request.url.host;
        if (!hosts.contains(host)) throw http.ClientException('refused');
        if (request.url.path.endsWith('/pairing')) {
          return http.Response('{"token":"token-$host"}', 201);
        }
        final body = request.url.path.endsWith('/health')
            ? {
                'status': 'ok',
                'version': '0.1.0',
                'local': false,
                'authorized':
                    request.headers['authorization'] == 'Bearer token-$host',
                'name': 'Attic',
              }
            : <Object>[];
        return http.Response(jsonEncode(body), 200);
      }),
    ),
  );
}

Future<void> _pump(WidgetTester tester, FakeSetup setup) async {
  await tester.pumpWidget(OffscreenMobileApp(controller: setup.controller()));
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

CoreChoice _server(String host) => CoreChoice.network(
  Uri.parse('https://$host:8421'),
  fingerprint: _fingerprint(host),
);

void main() {
  testWidgets('the first launch asks for a server and checks it', (
    tester,
  ) async {
    final setup = FakeSetup();
    await _pump(tester, setup);

    await _connectTo(tester, 'nas');
    expect(
      find.text('No Offscreen server answers at this address.'),
      findsOneWidget,
    );
    expect(setup.choice, isNull);

    setup.hosts.add('nas');
    await _connectTo(tester, 'nas');

    expect(setup.choice, _server('nas'));
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('an unreachable server can be retried', (tester) async {
    final setup = FakeSetup()..choice = _server('nas');
    await _pump(tester, setup);
    expect(
      find.text('The server https://nas:8421 cannot be reached.'),
      findsOneWidget,
    );

    setup.hosts.add('nas');
    await _select(tester, 'Retry');

    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('the settings change the server', (tester) async {
    final setup = FakeSetup()
      ..choice = _server('nas')
      ..hosts.addAll(['nas', 'attic']);
    await _pump(tester, setup);
    await _select(tester, 'Settings');
    expect(find.text('https://nas:8421'), findsOneWidget);

    await _select(tester, 'Change server');
    await _connectTo(tester, 'attic');

    expect(setup.choice, _server('attic'));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a server of the network is chosen without typing', (
    tester,
  ) async {
    final setup = FakeSetup()
      ..hosts.add('nas')
      ..found.add(
        DiscoveredServer(
          id: '1',
          name: 'Attic',
          fingerprint: _fingerprint('nas'),
          hosts: const ['nas'],
          port: 8421,
        ),
      );
    await _pump(tester, setup);

    await _select(tester, 'Attic');

    expect(setup.choice, _server('nas'));
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a new server is paired with its code', (tester) async {
    final setup = FakeSetup()
      ..pairings.clear()
      ..hosts.add('nas');
    await _pump(tester, setup);
    await _connectTo(tester, 'nas');
    expect(find.text('Pair with Attic'), findsOneWidget);
    expect(find.text('Security code: 6E6E 6E6E 6E6E 6E6E'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.ensureVisible(find.text('Pair'));
    await _select(tester, 'Pair');

    expect(setup.choice, _server('nas'));
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('a scanned QR code pairs once the user confirms', (tester) async {
    final setup = FakeSetup()
      ..pairings.clear()
      ..hosts.add('nas');
    await _pump(tester, setup);
    final link =
        'offscreen://pair?name=Living%20room&port=8421'
        '&fp=${_fingerprint('nas')}&code=123456&host=nas';

    await tester.binding.handlePushRoute(link);
    await tester.pumpAndSettle();
    expect(find.text('Pair this device with Living room?'), findsOneWidget);
    await _select(tester, 'Cancel');
    expect(setup.pairings, isEmpty);

    await tester.binding.handlePushRoute(link);
    await tester.pumpAndSettle();
    await _select(tester, 'Pair');

    expect(setup.choice, _server('nas'));
    expect(find.text('Home'), findsOneWidget);
  });
}
