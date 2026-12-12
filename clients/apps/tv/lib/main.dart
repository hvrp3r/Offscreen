import 'package:flutter/material.dart';
import 'package:offscreen_player/offscreen_player.dart';

import 'src/app.dart';
import 'src/media_argument.dart';

export 'src/app.dart';

void main(List<String> arguments) {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKitPlayer.ensureInitialized();
  runApp(
    OffscreenTvApp(
      initialMedia: mediaFromArguments(arguments),
      playerFactory: MediaKitPlayer.new,
    ),
  );
}
