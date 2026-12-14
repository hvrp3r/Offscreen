import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';
import 'remote_screen_test.dart' show listenToHaptics, openRemote;

const _tracks = [
  {'id': '1', 'language': 'eng'},
  {'id': '2', 'title': 'Commentary', 'language': 'fre'},
];

Map<String, dynamic> _entry(String id, String title) => {
  'id': id,
  'item': {'movieId': 1, 'title': title},
};

Future<void> _openMovie(WidgetTester tester, FakeCore core) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    OffscreenMobileApp(
      apiClient: fakeApiClient(
        core: core,
        movies: sampleMovies,
        movieDetail: sampleMovieDetail,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Library'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Big Buck Bunny'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a track is chosen from those of the player', (tester) async {
    final core = FakeCore(
      renderers: [
        sampleRenderer(
          audioTracks: _tracks,
          subtitleTracks: const [
            {'id': '1'},
          ],
          audioTrack: '1',
          subtitleTrack: 'no',
        ),
      ],
    );
    await openRemote(tester, core);

    await _tap(tester, find.text('Audio'));
    expect(find.text('eng'), findsOneWidget);
    await _tap(tester, find.text('Commentary · fre'));

    await _tap(tester, find.text('Subtitles'));
    expect(find.text('Off'), findsOneWidget);
    await _tap(tester, find.text('Track 1'));

    await _tap(tester, find.text('Subtitles'));
    await _tap(tester, find.text('Off'));

    expect(core.commands.map((command) => command.$2), [
      {'command': 'audioTrack', 'trackId': '2'},
      {'command': 'subtitleTrack', 'trackId': '1'},
      {'command': 'subtitleTrack', 'trackId': 'no'},
    ]);
  });

  testWidgets('nothing to choose shows no track buttons', (tester) async {
    await openRemote(
      tester,
      FakeCore(
        renderers: [
          sampleRenderer(
            audioTracks: const [
              {'id': '1'},
            ],
          ),
        ],
      ),
    );

    expect(find.text('Audio'), findsNothing);
    expect(find.text('Subtitles'), findsNothing);
  });

  testWidgets('the queue is shown, followed and changed', (tester) async {
    final semantics = tester.ensureSemantics();
    final haptics = listenToHaptics(tester);
    final core = FakeCore(
      renderers: [
        sampleRenderer(queue: [_entry('a', 'Spring'), _entry('b', 'Sprite')]),
      ],
    );
    await openRemote(tester, core);

    expect(find.text('Up next'), findsOneWidget);
    await _tap(tester, find.byTooltip('Move Spring down'));
    await _tap(tester, find.byTooltip('Move Sprite up'));
    await _tap(tester, find.byTooltip('Remove Sprite'));
    await _tap(tester, find.text('Clear queue'));
    await _tap(tester, find.text('Play next'));

    expect(core.queueRequests, [
      'POST tv/queue/a/move {"position":1}',
      'POST tv/queue/b/move {"position":0}',
      'DELETE tv/queue/b',
      'DELETE tv/queue',
    ]);
    expect(core.commands.single.$2, {'command': 'next'});
    expect(haptics, hasLength(5));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    core.socket!.emit('queue.changed', {
      'rendererId': 'tv',
      'items': <Object>[],
    });
    await tester.pumpAndSettle();

    expect(find.text('Up next'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a movie of the library is started on the player', (
    tester,
  ) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    await _openMovie(tester, core);

    await _tap(tester, find.text('Play on Living room TV'));

    expect(core.commands.single.$2, {
      'command': 'open',
      'item': {'movieId': 1, 'title': 'Big Buck Bunny'},
    });
    expect(find.text('Sent to Living room TV.'), findsOneWidget);

    await _tap(tester, find.text('Add to queue'));

    expect(core.queueRequests, [
      'POST tv/queue {"movieId":1,"title":"Big Buck Bunny"}',
    ]);
    expect(find.text('Added to the queue.'), findsOneWidget);
  });

  testWidgets('a full queue is told', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()])..commandStatus = 409;
    await _openMovie(tester, core);

    await _tap(tester, find.text('Add to queue'));

    expect(find.text('Added to the queue.'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a movie cannot be started without a player', (tester) async {
    await _openMovie(tester, FakeCore());

    expect(find.textContaining('Play on'), findsNothing);
    expect(
      find.text('Open Offscreen on the TV, connected to the same server.'),
      findsOneWidget,
    );
  });

  testWidgets('the library can be browsed with a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      OffscreenMobileApp(apiClient: fakeApiClient(movies: sampleMovies)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });
}
