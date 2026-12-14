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
  OffscreenApiClient clientFor(String baseUrl) =>
      OffscreenApiClient(baseUrl: baseUrl);
  runApp(
    OffscreenTvApp(
      controller: CoreController(
        store: PreferencesCoreChoiceStore(),
        clientFor: clientFor,
        localCore: LocalCore(
          client: clientFor(localCoreAddress),
          launcher: bundledCoreLauncher(),
        ),
      ),
      initialMedia: mediaFromArguments(arguments),
      playerFactory: MediaKitPlayer.new,
    ),
  );
}
