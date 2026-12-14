import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_player/offscreen_player.dart';

import 'src/app.dart';
import 'src/media_argument.dart';

export 'src/app.dart';

void main(List<String> arguments) {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKitPlayer.ensureInitialized();
  runApp(
    OffscreenTvApp(
      controller: CoreController(
        store: PreferencesCoreChoiceStore(),
        clientFor: OffscreenApiClient.new,
        localCore: LocalCore(
          client: OffscreenApiClient(baseUrl: localCoreAddress),
          launcher: bundledCoreLauncher(),
        ),
      ),
      initialMedia: mediaFromArguments(arguments),
      playerFactory: MediaKitPlayer.new,
    ),
  );
}
