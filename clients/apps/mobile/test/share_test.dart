import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';
import 'package:offscreen_mobile/src/share/shared_content.dart';

import 'fake_api_client.dart';

/// Stands for the Android activity: [shares] are handed over one by one.
void _activity(WidgetTester tester, List<Map<String, Object?>> shares) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    ShareInbox.channel,
    (call) async => shares.isEmpty ? null : shares.removeAt(0),
  );
  addTearDown(
    () => messenger.setMockMethodCallHandler(ShareInbox.channel, null),
  );
}

Future<void> _start(WidgetTester tester, FakeCore core) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    OffscreenMobileApp(apiClient: fakeApiClient(core: core)),
  );
  await tester.pumpAndSettle();
}

/// The activity says that another app shared something while the app runs.
Future<void> _shareNow(WidgetTester tester) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    ShareInbox.channel.name,
    const StandardMethodCodec().encodeMethodCall(const MethodCall('shared')),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// Lets a file of the disk be read, which the test clock does not do.
Future<void> _readFiles(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

File _song() {
  final folder = Directory.systemTemp.createTempSync('offscreen_share');
  addTearDown(() => folder.deleteSync(recursive: true));
  return File('${folder.path}/Song.mp3')..writeAsBytesSync([1, 2, 3]);
}

void main() {
  test('takes the https link out of a shared text', () {
    String? link(String text) =>
        switch (SharedContent.fromMap({'text': text})) {
          SharedLink(:final url) => url,
          _ => null,
        };

    expect(
      link('Look: https://example.org/a.mp4?x=1.'),
      'https://example.org/a.mp4?x=1',
    );
    expect(link('(https://example.org/film.webm)'), endsWith('film.webm'));
    expect(link('http://example.org/a.mp4'), isNull);
    expect(link('https://'), isNull);
    expect(link('nothing here'), isNull);
  });

  testWidgets('a shared link is sent only once confirmed', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    _activity(tester, [
      {'text': 'https://example.org/a.mp4'},
    ]);
    await _start(tester, core);

    expect(find.text('Send to the TV'), findsOneWidget);
    expect(find.text('https://example.org/a.mp4'), findsOneWidget);
    expect(core.commands, isEmpty);

    await tester.tap(find.text('Play on Living room TV'));
    await tester.pumpAndSettle();

    expect(core.commands.single.$2, {
      'command': 'open',
      'item': {'url': 'https://example.org/a.mp4'},
    });
    expect(find.text('Send to the TV'), findsNothing);
    expect(find.text('Sent to Living room TV.'), findsOneWidget);
  });

  testWidgets('cancelling sends nothing', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    _activity(tester, [
      {'text': 'https://example.org/a.mp4'},
    ]);
    await _start(tester, core);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(core.commands, isEmpty);
    expect(core.queueRequests, isEmpty);
  });

  testWidgets('music shared while the app runs is uploaded and queued', (
    tester,
  ) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    final shares = <Map<String, Object?>>[];
    _activity(tester, shares);
    await _start(tester, core);
    expect(find.text('Send to the TV'), findsNothing);

    final song = _song();
    shares.add({'path': song.path, 'name': 'Song.mp3'});
    await _shareNow(tester);

    expect(find.text('Song.mp3'), findsOneWidget);
    expect(core.uploads, isEmpty);

    await tester.tap(find.text('Add to queue'));
    await _readFiles(tester);

    expect(core.uploads.single.$1, 'Song.mp3');
    expect(core.uploads.single.$2, [1, 2, 3]);
    expect(core.queueRequests, ['POST tv/queue {"mediaId":"sent"}']);
    expect(find.text('Added to the queue.'), findsOneWidget);
  });

  testWidgets('a refused file is told', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()])..uploadStatus = 415;
    _activity(tester, [
      {'path': _song().path, 'name': 'Song.mp3'},
    ]);
    await _start(tester, core);

    await tester.tap(find.text('Play on Living room TV'));
    await _readFiles(tester);

    expect(find.text('Send to the TV'), findsOneWidget);
    expect(core.commands, isEmpty);
  });

  testWidgets('the address of a shared file opens no second screen', (
    tester,
  ) async {
    final shares = <Map<String, Object?>>[];
    _activity(tester, shares);
    await _start(tester, FakeCore(renderers: [sampleRenderer()]));
    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();

    shares.add({'text': 'https://example.org/a.mp4'});
    await _shareNow(tester);
    // Android passes the address of the file on, as it does a link.
    await tester.binding.handlePushRoute(
      'content://com.android.externalstorage.documents/document/song.mp3',
    );
    await tester.pumpAndSettle();

    expect(find.text('Send to the TV'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Living room TV'), findsOneWidget);
  });

  testWidgets('a share with nothing to play says why', (tester) async {
    _activity(tester, [
      {'text': 'hello'},
    ]);
    await _start(tester, FakeCore(renderers: [sampleRenderer()]));

    expect(
      find.text('There is no https link in what was shared.'),
      findsOneWidget,
    );
    expect(find.textContaining('Play on'), findsNothing);
  });

  testWidgets('sharing waits for a player', (tester) async {
    final core = FakeCore();
    _activity(tester, [
      {'text': 'https://example.org/a.mp4'},
    ]);
    await _start(tester, core);

    expect(find.textContaining('Play on'), findsNothing);

    core.socket!.emit('renderers', {
      'renderers': [sampleRenderer()],
    });
    await tester.pumpAndSettle();

    expect(find.text('Play on Living room TV'), findsOneWidget);
  });
}
