import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

Future<void> openRemote(
  WidgetTester tester,
  FakeCore core, {
  String label = 'Remote',
}) async {
  // Tall enough to show the whole remote without scrolling.
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    OffscreenMobileApp(apiClient: fakeApiClient(core: core)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

/// The vibrations asked of the system.
List<String> listenToHaptics(WidgetTester tester) {
  final haptics = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return haptics;
}

void main() {
  testWidgets('says that no player is connected', (tester) async {
    await openRemote(tester, FakeCore());

    expect(find.text('Not connected to a player.'), findsOneWidget);
    expect(find.byTooltip('Up'), findsNothing);
  });

  testWidgets('says that no player is connected in French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await openRemote(tester, FakeCore(), label: 'Télécommande');

    expect(find.text('Aucun lecteur connecté.'), findsOneWidget);
  });

  testWidgets('shows what the player is doing and follows it', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    await openRemote(tester, core);

    expect(find.text('Living room TV'), findsOneWidget);
    expect(find.text('Sintel'), findsOneWidget);
    expect(find.text('Playing'), findsOneWidget);
    expect(find.text('01:01'), findsOneWidget);
    expect(find.text('14:48'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);

    core.socket!.emit('playback.state', {
      'rendererId': 'tv',
      'state': sampleRenderer(status: 'paused', positionMs: 120000)['state'],
    });
    await tester.pumpAndSettle();

    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);
  });

  testWidgets('each button sends its command with a vibration', (tester) async {
    final haptics = listenToHaptics(tester);
    final core = FakeCore(renderers: [sampleRenderer()]);
    await openRemote(tester, core);

    for (final button in [
      find.byTooltip('Up'),
      find.byTooltip('Down'),
      find.byTooltip('Left'),
      find.byTooltip('Right'),
      find.text('OK'),
      find.text('Back'),
      find.byTooltip('Pause'),
      find.byTooltip('Back 10 seconds'),
      find.byTooltip('Forward 10 seconds'),
      find.byTooltip('Volume down'),
      find.byTooltip('Volume up'),
      find.byTooltip('Stop'),
    ]) {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    expect(core.commands.map((command) => command.$1).toSet(), {'tv'});
    expect(core.commands.map((command) => command.$2), [
      {'command': 'navigate', 'key': 'up'},
      {'command': 'navigate', 'key': 'down'},
      {'command': 'navigate', 'key': 'left'},
      {'command': 'navigate', 'key': 'right'},
      {'command': 'navigate', 'key': 'select'},
      {'command': 'navigate', 'key': 'back'},
      {'command': 'playPause'},
      {'command': 'seekBy', 'offsetMs': -10000},
      {'command': 'seekBy', 'offsetMs': 10000},
      {'command': 'volumeBy', 'volume': -10.0},
      {'command': 'volumeBy', 'volume': 10.0},
      {'command': 'stop'},
    ]);
    expect(haptics, hasLength(12));
  });

  testWidgets('the sliders seek and set the volume', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    await openRemote(tester, core);

    final sliders = find.byType(Slider);
    await tester.tapAt(tester.getCenter(sliders.first));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(sliders.last));
    await tester.pumpAndSettle();

    final seek = core.commands.first.$2;
    expect(seek['command'], 'seek');
    expect(seek['positionMs'], closeTo(444000, 5000));
    final volume = core.commands.last.$2;
    expect(volume['command'], 'volume');
    expect(volume['volume'], closeTo(50, 2));
  });

  testWidgets('nothing to play leaves only the directional pad', (
    tester,
  ) async {
    final core = FakeCore(
      renderers: [sampleRenderer(status: 'idle', title: null, durationMs: 0)],
    );
    await openRemote(tester, core);

    expect(find.text('Nothing is playing.'), findsOneWidget);
    for (final label in ['Play', 'Stop', 'Volume up', 'Back 10 seconds']) {
      final button = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip(label),
          matching: find.byType(IconButton),
        ),
      );
      expect(button.onPressed, isNull, reason: label);
    }

    expect(tester.widget<Slider>(find.byType(Slider).last).value, 80);
    await tester.tap(find.byTooltip('Up'));
    await tester.pumpAndSettle();

    expect(core.commands.single.$2, {'command': 'navigate', 'key': 'up'});
  });

  testWidgets('another player can be chosen', (tester) async {
    final core = FakeCore(
      renderers: [
        sampleRenderer(),
        sampleRenderer(id: 'bedroom', name: 'Bedroom TV', title: 'Spring'),
      ],
    );
    await openRemote(tester, core);

    await tester.tap(find.text('Living room TV'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bedroom TV').last);
    await tester.pumpAndSettle();

    expect(find.text('Spring'), findsOneWidget);

    await tester.tap(find.byTooltip('Up'));
    await tester.pumpAndSettle();

    expect(core.commands.single.$1, 'bedroom');
  });

  testWidgets('says when a command was not received', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()])..commandStatus = 404;
    await openRemote(tester, core);

    await tester.tap(find.byTooltip('Up'));
    await tester.pumpAndSettle();

    expect(find.text('The TV did not receive the command.'), findsOneWidget);
  });

  testWidgets('connects again after losing the server', (tester) async {
    final core = FakeCore(renderers: [sampleRenderer()]);
    await openRemote(tester, core);
    final first = core.socket!;

    first.drop();
    await tester.pumpAndSettle();
    expect(find.text('Not connected to a player.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(core.socket, isNot(same(first)));
    expect(find.text('Sintel'), findsOneWidget);
  });

  testWidgets('buttons are large enough and named for a screen reader', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await openRemote(tester, FakeCore(renderers: [sampleRenderer()]));

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the remote scrolls when the text is large', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final core = FakeCore(renderers: [sampleRenderer()]);
    await openRemote(tester, core);
    tester.view.physicalSize = const Size(720, 1280);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Back'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(core.commands.single.$2, {'command': 'navigate', 'key': 'back'});
  });
}
