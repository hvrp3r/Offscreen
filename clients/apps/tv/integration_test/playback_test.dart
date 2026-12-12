import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:offscreen_player/offscreen_player.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKitPlayer.ensureInitialized();

  for (final name in ['sample.mp4', 'sample.mkv', 'sample.webm']) {
    testWidgets('plays $name', (tester) async {
      final player = MediaKitPlayer();
      addTearDown(player.dispose);
      final media = Uri.file(
        File('integration_test/media/$name').absolute.path,
      );

      await tester.runAsync(() async {
        final playing = player.stateChanges
            .firstWhere(
              (state) =>
                  state.error != null ||
                  state.position >= const Duration(milliseconds: 500),
            )
            .timeout(const Duration(seconds: 15));
        await player.open(media);
        final state = await playing;

        expect(state.error, isNull);
        expect(state.duration, greaterThan(const Duration(seconds: 2)));
      });
    });
  }
}
