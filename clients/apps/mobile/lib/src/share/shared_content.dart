import 'dart:async';

import 'package:flutter/services.dart';

/// Something another app shared with this one.
sealed class SharedContent {
  const SharedContent();

  /// From what the Android activity hands over.
  factory SharedContent.fromMap(Map<String, Object?> map) {
    if (map['path'] case final String path) {
      return SharedFile(path: path, name: map['name']! as String);
    }
    switch (map['error']) {
      case 'tooLarge':
        return const SharedProblem(ShareProblem.tooLarge);
      case 'unreadable':
        return const SharedProblem(ShareProblem.unreadable);
    }
    final link = _link.firstMatch(map['text'] as String? ?? '')?.group(0);
    final url = link?.replaceFirst(_punctuation, '');
    return url == null || Uri.tryParse(url)?.host.isNotEmpty != true
        ? const SharedProblem(ShareProblem.noLink)
        : SharedLink(url);
  }

  static final _link = RegExp(r'https://[^\s<>"]+', caseSensitive: false);
  static final _punctuation = RegExp(r'[.,;:!?)\]]+$');
}

class SharedLink extends SharedContent {
  const SharedLink(this.url);

  final String url;
}

/// A music file, copied where this app can read it.
class SharedFile extends SharedContent {
  const SharedFile({required this.path, required this.name});

  final String path;
  final String name;
}

enum ShareProblem { noLink, tooLarge, unreadable }

class SharedProblem extends SharedContent {
  const SharedProblem(this.problem);

  final ShareProblem problem;
}

/// What the other apps send, handed over by the Android activity.
class ShareInbox {
  ShareInbox(this.onShared);

  static const channel = MethodChannel('org.offscreen/share');

  static ShareInbox? _listening;

  final void Function(SharedContent content) onShared;

  void open() {
    _listening = this;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') unawaited(_take());
    });
    unawaited(_take());
  }

  void close() {
    // The inbox that replaced this one keeps listening.
    if (_listening != this) return;
    _listening = null;
    channel.setMethodCallHandler(null);
  }

  Future<void> _take() async {
    try {
      final map = await channel.invokeMapMethod<String, Object?>('take');
      if (map != null && _listening == this) {
        onShared(SharedContent.fromMap(map));
      }
    } on MissingPluginException {
      // Only Android shares with the app.
    }
  }
}
