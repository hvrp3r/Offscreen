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

import 'fake_api_client.dart';
import 'fake_player.dart';

/// The cores of this computer and of the network, and what is kept of them.
class FakeSetup implements CoreChoiceStore {
  CoreChoice? choice;

  /// Whether each reachable host sees the client as local.
  final hosts = <String, bool>{};
  final processes = <FakeCoreProcess>[];
  bool bundled = true;

  /// Makes the library fail while the health check still answers.
  bool libraryDown = false;

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;

  OffscreenApiClient client(String baseUrl) => OffscreenApiClient(
    baseUrl: baseUrl,
    httpClient: MockClient((request) async {
      final local = hosts[request.url.host];
      if (local == null) throw http.ClientException('refused');
      final path = request.url.path.replaceFirst('/api/v1/', '');
      if (libraryDown && path.startsWith('library/')) {
        throw http.ClientException('reset');
      }
      final body = switch (path) {
        'health' => {'status': 'ok', 'version': '0.1.0', 'local': local},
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
    localCore: LocalCore(
      client: client(localCoreAddress),
      launcher: bundled
          ? () async {
              hosts['localhost'] = true;
              final process = FakeCoreProcess();
              processes.add(process);
              return process;
            }
          : null,
    ),
  );
}

class FakeCoreProcess implements CoreProcess {
  final _exit = Completer<void>();
  bool stopped = false;

  @override
  Future<void> get exited => _exit.future;

  @override
  Future<void> stop() async {
    stopped = true;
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

final _nas = CoreChoice.network(Uri.parse('http://nas:8420'));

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
      find.text('The server http://nas:8420 cannot be reached.'),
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
      find.text('The server http://nas:8420 cannot be reached.'),
      findsOneWidget,
    );
  });

  testWidgets('a remote server keeps its sources to itself', (tester) async {
    final setup = FakeSetup()
      ..choice = _nas
      ..hosts['nas'] = false;
    await _pump(tester, setup);

    await _select(tester, 'Sources');

    expect(
      find.text(
        'Sources can only be managed on the computer that runs the server.',
      ),
      findsOneWidget,
    );
    expect(find.text('smb://nas/films'), findsOneWidget);
    for (final action in [
      'Add network share',
      'Add folder',
      'Scan',
      'Remove',
    ]) {
      expect(find.text(action), findsNothing, reason: action);
    }
  });

  testWidgets('a remote server says why a movie cannot be played', (
    tester,
  ) async {
    final setup = FakeSetup()
      ..choice = _nas
      ..hosts['nas'] = false;
    await _pump(tester, setup);
    await _press(tester, LogicalKeyboardKey.arrowRight);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(
      find.text(
        'For now, playback only works on the computer that runs the server.',
      ),
      findsOneWidget,
    );
    expect(find.text('Play'), findsNothing);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Home'), findsOneWidget);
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
