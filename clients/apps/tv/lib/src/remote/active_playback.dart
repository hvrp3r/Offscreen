import 'package:flutter/foundation.dart';
import 'package:offscreen_api/offscreen_api.dart';

/// A player on screen that a remote can drive.
abstract interface class PlaybackTarget {
  RendererState get remoteState;

  void handle(RendererCommand command);
}

/// The player on screen, if any.
class ActivePlayback extends ChangeNotifier {
  PlaybackTarget? _target;

  PlaybackTarget? get target => _target;

  RendererState get state => _target?.remoteState ?? const RendererState();

  void attach(PlaybackTarget target) {
    _target = target;
    notifyListeners();
  }

  void detach(PlaybackTarget target) {
    if (_target != target) return;
    _target = null;
    notifyListeners();
  }

  /// Called by the target each time what it plays changes.
  void changed(PlaybackTarget target) {
    if (_target == target) notifyListeners();
  }
}
