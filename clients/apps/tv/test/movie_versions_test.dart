import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_tv/main.dart';
import 'package:offscreen_tv/src/player_screen.dart';

import 'fake_events.dart';
import 'fake_player.dart';

const _media = 'https://archive.org/download/Sintel/sintel.mp4';
const _stream = 'http://localhost:9090/api/v1/stream/7';

Map<String, dynamic> _file({bool available = true}) => {
  'id': 3,
  'source': 'Videos',
  'available': available,
  'file': {'id': 7, 'name': 'Sintel.mkv', 'size': 4200000000},
};

Map<String, dynamic> _content({bool available = true}) => {
  'id': 4,
  'source': 'Free films',
  'available': available,
  'content': {
    'sourceId': 'org.offscreen.internet-archive',
    'itemId': 'Sintel',
    'licenseName': 'CC BY 3.0',
    'credit': 'Blender Foundation',
  },
};

/// A core with one film, whose content source can be made to fail or wait.
class _Core {
  _Core({List<Map<String, dynamic>>? versions, this.preferred = 3})
    : versions = versions ?? [_file(), _content()];

  List<Map<String, dynamic>> versions;
  int? preferred;

  /// The error code the core answers with, if any.
  String? error;

  /// Holds the address of a content item.
  Completer<void>? gate;

  /// Whether the walk of the content sources has listed the film.
  bool indexed = true;

  final requests = <String>[];

  late final client = OffscreenApiClient(
    baseUrl: 'http://localhost:9090',
    httpClient: http_testing.MockClient(_answer),
    eventConnector: silentEvents,
  );

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    requests.add('${request.method} $path');
    if (path.endsWith('/library/movies')) {
      return _json([
        if (indexed)
          {'id': 1, 'title': 'Sintel', 'year': 2010, 'license': 'CC BY 3.0'},
      ]);
    }
    if (path.endsWith('/library/movies/1')) {
      return _json({
        'id': 1,
        'title': 'Sintel',
        'preferredVersionId': preferred,
        'versions': versions,
      });
    }
    if (path.endsWith('/media')) {
      await gate?.future;
      if (error case final code?) return _json({'error': code}, 502);
      return _json({'url': _media, 'mimeType': 'video/mp4'});
    }
    if (path.endsWith('/used')) return http.Response('', 204);
    return _json(<Object>[]);
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

bool _focused(WidgetTester tester, String text) =>
    Focus.of(tester.element(find.text(text))).hasPrimaryFocus;

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<void> _openLibrary(
  WidgetTester tester,
  _Core core, {
  FakePlayer? player,
}) async {
  await tester.pumpWidget(
    OffscreenTvApp(
      apiClient: core.client,
      playerFactory: () => player ?? FakePlayer(),
    ),
  );
  await tester.pumpAndSettle();
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _press(tester, LogicalKeyboardKey.enter);
}

Future<void> _openFilm(
  WidgetTester tester,
  _Core core, {
  FakePlayer? player,
}) async {
  await _openLibrary(tester, core, player: player);
  await tester.tap(find.text('Sintel'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the library shows the license of a content item', (
    tester,
  ) async {
    await _openLibrary(tester, _Core());

    expect(find.text('Sintel'), findsOneWidget);
    expect(find.text('CC BY 3.0'), findsOneWidget);
  });

  testWidgets('choosing the library again lists what was indexed since', (
    tester,
  ) async {
    final core = _Core()..indexed = false;
    await _openLibrary(tester, core);
    expect(find.text('No Movies in your library yet.'), findsOneWidget);

    core.indexed = true;
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('Sintel'), findsOneWidget);
  });

  testWidgets('lists the versions, and one press plays the preferred one', (
    tester,
  ) async {
    final core = _Core();
    final player = FakePlayer();
    await _openFilm(tester, core, player: player);

    expect(find.text('Sintel.mkv  ·  4.2 GB'), findsOneWidget);
    expect(find.text('CC BY 3.0  ·  Blender Foundation'), findsOneWidget);
    expect(_focused(tester, 'Videos'), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(player.calls, ['open $_stream']);
    expect(
      core.requests,
      contains('POST /api/v1/library/movies/1/versions/3/used'),
    );
  });

  testWidgets('plays another version, and back focuses it again', (
    tester,
  ) async {
    final core = _Core();
    final player = FakePlayer();
    await _openFilm(tester, core, player: player);
    await _press(tester, LogicalKeyboardKey.arrowDown);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(player.calls, ['open $_media']);
    expect(player.access, isNull);
    expect(
      core.requests,
      contains('POST /api/v1/library/movies/1/versions/4/used'),
    );

    await _press(tester, LogicalKeyboardKey.escape);
    expect(_focused(tester, 'Free films'), isTrue);
  });

  testWidgets('focuses the version the core prefers', (tester) async {
    await _openFilm(tester, _Core(preferred: 4));

    expect(_focused(tester, 'Free films'), isTrue);
  });

  testWidgets('skips a version that cannot be played', (tester) async {
    final core = _Core(versions: [_file(), _content(available: false)]);
    final player = FakePlayer();
    await _openFilm(tester, core, player: player);

    await _press(tester, LogicalKeyboardKey.arrowDown);

    expect(
      find.text('Unavailable  ·  CC BY 3.0  ·  Blender Foundation'),
      findsOneWidget,
    );
    expect(_focused(tester, 'Videos'), isTrue);
    await tester.tap(find.text('Free films'));
    await tester.pumpAndSettle();
    expect(player.calls, isEmpty);
  });

  testWidgets('back leaves a film that cannot be played', (tester) async {
    await _openFilm(
      tester,
      _Core(versions: [_content(available: false)], preferred: null),
    );

    await _press(tester, LogicalKeyboardKey.escape);

    expect(find.text('Play from'), findsNothing);
  });

  testWidgets('does not play once the film is left', (tester) async {
    final core = _Core(versions: [_content()], preferred: 4);
    final player = FakePlayer();
    await _openFilm(tester, core, player: player);
    core.gate = Completer<void>();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Preparing playback…'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    core.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(PlayerScreen), findsNothing);
    expect(player.calls, isEmpty);
  });

  testWidgets('says why a content item cannot be played', (tester) async {
    final core = _Core(versions: [_content()], preferred: 4)
      ..error = 'sourceStopped';
    await _openFilm(tester, core);

    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.byType(PlayerScreen), findsNothing);
    expect(
      find.text('The film catalog stopped working. Restart Offscreen.'),
      findsOneWidget,
    );
    expect(_focused(tester, 'Free films'), isTrue);
  });
}
