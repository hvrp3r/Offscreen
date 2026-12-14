import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_events.dart';

/// An in-memory core, holding just enough to manage sources.
class FakeCore {
  final requests = <String>[];
  final bodies = <String, Map<String, dynamic>>{};
  final sources = <Map<String, dynamic>>[];
  final failures = <String, String>{};
  bool down = false;

  OffscreenApiClient get client => OffscreenApiClient(
    baseUrl: 'http://localhost:9090',
    httpClient: MockClient(_handle),
    eventConnector: silentEvents,
  );

  Future<http.Response> _handle(http.Request request) async {
    final path = request.url.path.replaceFirst('/api/v1/', '');
    final call = '${request.method} $path';
    if (path.startsWith('library/')) {
      requests.add(call);
      return http.Response('[]', 200);
    }
    if (down) throw http.ClientException('refused');

    requests.add(call);
    if (request.body.isNotEmpty) {
      bodies[call] = jsonDecode(request.body) as Map<String, dynamic>;
    }
    if (failures[call] case final error?) {
      return http.Response(jsonEncode({'error': error}), 422);
    }

    return switch (call) {
      'GET sources' => http.Response(jsonEncode(sources), 200),
      'POST sources/shares' => http.Response(
        jsonEncode({
          'address': 'smb://nas',
          'shares': ['films', 'music'],
        }),
        200,
      ),
      'POST sources/test' => http.Response('', 204),
      'POST sources' => _add(bodies[call]!),
      'DELETE sources/1' => _remove(),
      'POST sources/1/scan' => http.Response(
        jsonEncode({'added': 3, 'removed': 0, 'moved': 0, 'modified': 0}),
        200,
      ),
      _ => http.Response('', 404),
    };
  }

  http.Response _add(Map<String, dynamic> body) {
    sources.add({
      'id': 1,
      'name': body['name'],
      'kind': body['kind'],
      'uri': body['uri'],
    });
    return http.Response('{}', 201);
  }

  http.Response _remove() {
    sources.clear();
    return http.Response('', 204);
  }
}

const _nas = {'id': 1, 'name': 'NAS', 'kind': 'smb', 'uri': 'smb://nas/films'};

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

Future<void> _openSources(
  WidgetTester tester,
  FakeCore core, {
  Locale? locale,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (locale != null) {
    tester.platformDispatcher.localesTestValue = [locale];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
  }

  await tester.pumpWidget(OffscreenTvApp(apiClient: core.client));
  await tester.pumpAndSettle();
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _press(tester, LogicalKeyboardKey.enter);
  await _press(tester, LogicalKeyboardKey.arrowRight);
}

/// The label of the button, or of the text field, that has the focus.
String? _focused() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return null;

  final field = context.findAncestorWidgetOfExactType<TextField>();
  if (field != null) return field.decoration?.labelText;

  String? label;
  void visit(Element element) {
    final widget = element.widget;
    if (widget is Text) label ??= widget.data;
    element.visitChildren(visit);
  }

  (context as Element).visitChildren(visit);
  return label;
}

TextField _field(WidgetTester tester, String label) => tester.widget<TextField>(
  find.ancestor(of: find.text(label), matching: find.byType(TextField)),
);

Future<void> _enter(WidgetTester tester, String text) async {
  tester.testTextInput.enterText(text);
  await tester.pumpAndSettle();
}

Future<void> _fillShareForm(WidgetTester tester) async {
  await _press(tester, LogicalKeyboardKey.enter);
  await _enter(tester, 'nas');
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _enter(tester, 'tester');
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await _enter(tester, 'sample-password');
  await _press(tester, LogicalKeyboardKey.arrowDown);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('adds a share with the remote only', (tester) async {
    final core = FakeCore();
    await _openSources(tester, core);
    expect(_focused(), 'Add network share');

    await _fillShareForm(tester);
    expect(core.bodies['POST sources/shares'], {
      'host': 'nas',
      'username': 'tester',
      'password': 'sample-password',
      'domain': '',
    });
    expect(_focused(), 'films');

    await _press(tester, LogicalKeyboardKey.enter);
    expect(_focused(), 'Add source');
    await _press(tester, LogicalKeyboardKey.enter);

    expect(core.bodies['POST sources'], {
      'name': 'films',
      'kind': 'smb',
      'uri': 'smb://nas/films',
      'username': 'tester',
      'password': 'sample-password',
      'domain': '',
    });
    expect(find.text('smb://nas/films'), findsOneWidget);
    expect(_focused(), 'Add network share');
  });

  testWidgets('tests a folder of a share before adding it', (tester) async {
    final core = FakeCore();
    await _openSources(tester, core);
    await _fillShareForm(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focused(), 'Folder in the share (optional)');
    await _enter(tester, r'Movies\Classics');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focused(), 'Test connection');
    await _press(tester, LogicalKeyboardKey.enter);

    expect(
      core.bodies['POST sources/test']!['uri'],
      'smb://nas/films/Movies/Classics',
    );
    expect(find.text('Connection successful.'), findsOneWidget);
    expect(core.requests, isNot(contains('POST sources')));
  });

  testWidgets('forgets the password once the form is sent', (tester) async {
    final core = FakeCore();
    await _openSources(tester, core);
    await _fillShareForm(tester);
    await _press(tester, LogicalKeyboardKey.escape);

    expect(_field(tester, 'Password').controller!.text, isEmpty);
    expect(_field(tester, 'Password').obscureText, isTrue);
    expect(find.textContaining('sample-password'), findsNothing);
  });

  testWidgets('explains a refused sign-in and stays on the form', (
    tester,
  ) async {
    final core = FakeCore()..failures['POST sources/shares'] = 'accessDenied';
    await _openSources(tester, core);
    await _fillShareForm(tester);

    expect(
      find.text('Access denied. Check the user name and password.'),
      findsOneWidget,
    );
    expect(_field(tester, 'Password').controller!.text, isEmpty);
    expect(_focused(), 'Domain (optional)');
  });

  testWidgets('back walks the steps one at a time', (tester) async {
    final core = FakeCore();
    await _openSources(tester, core);
    await _fillShareForm(tester);
    await _press(tester, LogicalKeyboardKey.enter);

    await _press(tester, LogicalKeyboardKey.escape);
    expect(_focused(), 'films');
    await _press(tester, LogicalKeyboardKey.escape);
    expect(find.text('Server name or address'), findsOneWidget);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(_focused(), 'Add network share');
  });

  testWidgets('adds a local folder, named after it', (tester) async {
    final core = FakeCore();
    await _openSources(tester, core);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(), 'Add folder');
    await _press(tester, LogicalKeyboardKey.enter);
    await _enter(tester, r'D:\Media\Films');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowDown);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(), 'Add source');
    await _press(tester, LogicalKeyboardKey.enter);

    expect(core.bodies['POST sources'], {
      'name': 'Films',
      'kind': 'local',
      'uri': r'D:\Media\Films',
    });
  });

  testWidgets('scans a source and reloads the library', (tester) async {
    final core = FakeCore()..sources.add(_nas);
    await _openSources(tester, core);
    // Right from the rail reaches the row level with it.
    expect(_focused(), 'Scan');
    await _press(tester, LogicalKeyboardKey.arrowUp);
    expect(_focused(), 'Add network share');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focused(), 'Scan');
    core.requests.clear();
    await _press(tester, LogicalKeyboardKey.enter);

    expect(
      find.text('Added: 3 · Removed: 0 · Moved: 0 · Modified: 0'),
      findsOneWidget,
    );
    expect(core.requests, contains('GET library/movies'));
    expect(core.requests, contains('GET library/recent'));
    expect(_focused(), 'Scan');
  });

  testWidgets('moves between the rows and the rail', (tester) async {
    final core = FakeCore()
      ..sources.addAll([
        _nas,
        {'id': 2, 'name': 'USB', 'kind': 'local', 'uri': r'E:\Films'},
      ]);
    await _openSources(tester, core);

    expect(_focused(), 'Scan');
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(), 'Remove');
    await _press(tester, LogicalKeyboardKey.arrowDown);
    expect(_focused(), 'Remove');
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(_focused(), 'Scan');
    await _press(tester, LogicalKeyboardKey.arrowLeft);
    expect(find.byType(TextField), findsNothing);
    expect(_focused(), isIn(['Home', 'Library', 'Sources', 'Settings']));
  });

  testWidgets('removes a source only once confirmed', (tester) async {
    final core = FakeCore()..sources.add(_nas);
    await _openSources(tester, core);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    expect(_focused(), 'Remove');

    await _press(tester, LogicalKeyboardKey.enter);
    expect(find.text('Remove NAS?'), findsOneWidget);
    expect(_focused(), 'Cancel');
    await _press(tester, LogicalKeyboardKey.enter);
    expect(core.requests, isNot(contains('DELETE sources/1')));
    expect(_focused(), 'Remove');

    await _press(tester, LogicalKeyboardKey.enter);
    await _press(tester, LogicalKeyboardKey.arrowRight);
    await _press(tester, LogicalKeyboardKey.enter);

    expect(core.requests, contains('DELETE sources/1'));
    expect(find.text('No source added yet.'), findsOneWidget);
    expect(_focused(), 'Add network share');
  });

  testWidgets('offers to retry when the core does not answer', (tester) async {
    final core = FakeCore()..down = true;
    await _openSources(tester, core);
    expect(
      find.text('The Offscreen service is not responding.'),
      findsOneWidget,
    );

    core.down = false;
    // Right from the rail reaches the button level with it.
    expect(_focused(), 'Retry');
    await _press(tester, LogicalKeyboardKey.enter);

    expect(find.text('No source added yet.'), findsOneWidget);
    expect(_focused(), 'Add network share');
  });

  testWidgets('is translated to French', (tester) async {
    final core = FakeCore()..sources.add(_nas);
    await _openSources(tester, core, locale: const Locale('fr'));

    expect(find.text('Ajouter un partage réseau'), findsOneWidget);
    expect(find.text('Analyser'), findsOneWidget);
    expect(find.text('Retirer'), findsOneWidget);
  });
}
