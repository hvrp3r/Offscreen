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

import 'fake_player.dart';

const _source = 'org.offscreen.internet-archive';
const _sintel = 'https://archive.org/download/Sintel/sintel.mp4';

Map<String, dynamic> _film(String id, String title, {int? year}) => {
  'id': id,
  'title': title,
  'license': {
    'name': 'CC BY 3.0',
    'url': 'https://creativecommons.org/licenses/by/3.0/',
  },
  'year': year,
  'credit': 'Blender Foundation',
};

/// A core with one source of free films, which can be made to fail or wait.
class _Core {
  /// The error code the core answers with, if any.
  String? error;

  /// Holds the answer to the next request.
  Completer<void>? gate;

  final requests = <String>[];

  late final client = OffscreenApiClient(
    baseUrl: 'http://localhost:9090',
    httpClient: http_testing.MockClient(_answer),
  );

  Future<http.Response> _answer(http.Request request) async {
    final path = request.url.path;
    if (!path.startsWith('/api/v1/content')) return http.Response('[]', 200);
    requests.add(request.url.toString());
    await gate?.future;
    if (error case final code?) return _json({'error': code}, 502);

    if (path == '/api/v1/content') {
      return _json([
        {'id': _source, 'name': 'Free films'},
      ]);
    }
    if (path.endsWith('/collections')) {
      return _json([
        {
          'id': 'blender',
          'title': 'Blender open movies',
          'description': 'Short films made with Blender.',
        },
      ]);
    }
    if (path.endsWith('/items')) {
      return request.url.queryParameters['cursor'] == '2'
          ? _json({
              'items': [_film('wing_it', 'Wing It!')],
            })
          : _json({
              'items': [
                _film('Sintel', 'Sintel', year: 2010),
                _film('Tears-of-Steel', 'Tears of Steel'),
              ],
              'nextCursor': '2',
            });
    }
    if (path.endsWith('/media')) {
      return _json({'url': _sintel, 'mimeType': 'video/mp4'});
    }
    return http.Response('Not found', 404);
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

bool _focused(WidgetTester tester, Finder finder) =>
    Focus.of(tester.element(finder)).hasPrimaryFocus;

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// Opens the free films from the rail and moves to the first collection.
Future<void> _openFreeFilms(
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
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _press(tester, LogicalKeyboardKey.enter);
  await _press(tester, LogicalKeyboardKey.arrowRight);
}

void main() {
  testWidgets('lists the collections, then their films with a license', (
    tester,
  ) async {
    final core = _Core();
    await _openFreeFilms(tester, core);

    expect(_focused(tester, find.text('Blender open movies')), isTrue);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('Sintel'), findsOneWidget);
    expect(find.text('2010  ·  Blender Foundation'), findsOneWidget);
    expect(find.text('CC BY 3.0'), findsNWidgets(2));
    expect(_focused(tester, find.text('Sintel')), isTrue);
    expect(
      core.requests.last,
      'http://localhost:9090/api/v1/content/$_source'
      '/collections/blender/items',
    );
  });

  testWidgets('plays a film, and back returns step by step', (tester) async {
    final player = FakePlayer();
    await _openFreeFilms(tester, _Core(), player: player);
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.byType(PlayerScreen), findsOneWidget);
    expect(player.calls, ['open $_sintel']);
    expect(player.access, isNull);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(PlayerScreen), findsNothing);
    expect(_focused(tester, find.text('Tears of Steel')), isTrue);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.byType(CollectionScreen), findsNothing);
    expect(_focused(tester, find.text('Blender open movies')), isTrue);

    await _press(tester, LogicalKeyboardKey.escape);
    // The label of the rail comes before the title of the screen.
    expect(_focused(tester, find.text('Free films').first), isTrue);
  });

  testWidgets('loads the next films and moves to the first of them', (
    tester,
  ) async {
    await _openFreeFilms(tester, _Core());
    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('Wing It!'), findsOneWidget);
    expect(find.text('More films'), findsNothing);
    expect(_focused(tester, find.text('Wing It!')), isTrue);
  });

  testWidgets('shows that films are loading, and back still leaves', (
    tester,
  ) async {
    final core = _Core();
    await _openFreeFilms(tester, core);
    core.gate = Completer<void>();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Loading films…'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CollectionScreen), findsNothing);

    core.gate!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not play once the film list is left', (tester) async {
    final core = _Core();
    final player = FakePlayer();
    await _openFreeFilms(tester, core, player: player);
    await _press(tester, LogicalKeyboardKey.enter);
    core.gate = Completer<void>();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('Preparing playback…'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    core.gate!.complete();
    await tester.pumpAndSettle();

    expect(find.byType(PlayerScreen), findsNothing);
    expect(player.calls, isEmpty);
  });

  testWidgets('says why a film cannot be played', (tester) async {
    final core = _Core();
    await _openFreeFilms(tester, core);
    await _press(tester, LogicalKeyboardKey.enter);
    core.error = 'sourceStopped';

    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.byType(PlayerScreen), findsNothing);
    expect(
      find.text('The film catalog stopped working. Restart Offscreen.'),
      findsOneWidget,
    );
    expect(_focused(tester, find.text('Sintel')), isTrue);
  });

  testWidgets('retries a film list that could not be loaded', (tester) async {
    final core = _Core();
    await _openFreeFilms(tester, core);
    core.error = 'sourceFailed';
    await _press(tester, LogicalKeyboardKey.enter);
    expect(
      find.textContaining('The film catalog cannot be reached'),
      findsOneWidget,
    );

    core.error = null;
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('Sintel'), findsOneWidget);
    expect(_focused(tester, find.text('Sintel')), isTrue);
  });

  testWidgets('retries the collections that could not be loaded', (
    tester,
  ) async {
    final core = _Core()..error = 'sourceFailed';
    await _openFreeFilms(tester, core);
    expect(_focused(tester, find.text('Retry')), isTrue);

    core.error = null;
    await _press(tester, LogicalKeyboardKey.enter);

    expect(_focused(tester, find.text('Blender open movies')), isTrue);
  });
}
