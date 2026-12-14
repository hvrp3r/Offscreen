import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_mobile/main.dart';

/// The servers of the network, and the choice kept by the app.
class FakeSetup implements CoreChoiceStore {
  CoreChoice? choice;
  final hosts = <String>{};

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;

  CoreController controller() => CoreController(
    store: this,
    clientFor: (baseUrl) => OffscreenApiClient(
      baseUrl: baseUrl,
      httpClient: MockClient((request) async {
        if (!hosts.contains(request.url.host)) {
          throw http.ClientException('refused');
        }
        final body = request.url.path.endsWith('/health')
            ? {'status': 'ok', 'version': '0.1.0', 'local': false}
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

CoreChoice _server(String host) =>
    CoreChoice.network(Uri.parse('http://$host:8420'));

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
      find.text('The server http://nas:8420 cannot be reached.'),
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
    expect(find.text('http://nas:8420'), findsOneWidget);

    await _select(tester, 'Change server');
    await _connectTo(tester, 'attic');

    expect(setup.choice, _server('attic'));
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });
}
