import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_player/offscreen_player.dart';

import 'src/app.dart';
import 'src/media_argument.dart';

export 'src/app.dart';

const _defaultBaseUrl = 'http://localhost:8420';

void main(List<String> arguments) {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKitPlayer.ensureInitialized();
  final apiClient = OffscreenApiClient(baseUrl: _defaultBaseUrl);
  runApp(
    OffscreenTvApp(
      apiClient: apiClient,
      initialMedia: mediaFromArguments(arguments),
      playerFactory: MediaKitPlayer.new,
    ),
  );
}
