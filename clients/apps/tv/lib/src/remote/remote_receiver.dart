import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_player/offscreen_player.dart';

import '../media_access.dart';
import '../playback_scope.dart';
import '../player_screen.dart';
import '../widgets/content_failure.dart';
import 'active_playback.dart';
import 'remote_keys.dart';

/// Makes this TV a player that remotes can drive, while a core is connected.
class RemoteReceiver extends StatefulWidget {
  const RemoteReceiver({
    required this.playback,
    required this.navigator,
    required this.messenger,
    required this.child,
    this.apiClient,
    super.key,
  });

  /// How often the position is told while nothing else changes.
  static const positionInterval = Duration(seconds: 1);

  /// A core that is already there, without a [ConnectionScope].
  final OffscreenApiClient? apiClient;
  final ActivePlayback playback;
  final GlobalKey<NavigatorState> navigator;
  final GlobalKey<ScaffoldMessengerState> messenger;
  final Widget child;

  @override
  State<RemoteReceiver> createState() => _RemoteReceiverState();
}

class _RemoteReceiverState extends State<RemoteReceiver> {
  final _keys = RemoteKeys();
  EventsLink? _link;
  RendererState _sent = const RendererState();
  Timer? _positionTimer;
  String _name = '';
  // What a remote asked for last wins over what is still being looked up.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    widget.playback.addListener(_report);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _name =
        hostDeviceName() ??
        OffscreenLocalizations.of(context).deviceDefaultName;

    final controller = ConnectionScope.maybeOf(context)?.controller;
    final client = controller == null
        ? widget.apiClient
        : controller.status == CoreStatus.connected
        ? controller.client
        : null;
    if (identical(client, _link?.client)) return;

    _link?.dispose();
    _link = null;
    if (client == null) return;
    final link = EventsLink(
      client: client,
      onEvent: _handle,
      onOpen: _register,
    );
    _link = link;
    unawaited(link.open());
  }

  @override
  void dispose() {
    widget.playback.removeListener(_report);
    _positionTimer?.cancel();
    _link?.dispose();
    _keys.dispose();
    super.dispose();
  }

  void _register() {
    _link?.send('renderer.register', {'name': _name});
    _send();
  }

  void _handle(CoreEvent event) {
    if (event is! CommandReceived) return;
    switch (event.command) {
      case NavigateCommand(:final key):
        if (!_keys.press(key) && key == NavigationKey.back) {
          unawaited(widget.navigator.currentState?.maybePop());
        }
      case OpenCommand(:final item):
        unawaited(_open(item));
      case final command:
        widget.playback.target?.handle(command);
    }
  }

  Future<void> _open(PlayItem item) async {
    final client = _link?.client;
    if (client == null) return;
    final asked = ++_asked;
    final l10n = OffscreenLocalizations.of(context);
    final createPlayer = PlaybackScope.playerFactoryOf(context);

    final Uri media;
    MediaAccess? access;
    try {
      if (item.movieId case final movieId?) {
        final movie = await client.getMovie(movieId);
        final wanted = item.versionId ?? movie?.preferredVersionId;
        final version = movie?.versions
            .where((version) => version.available && version.id == wanted)
            .firstOrNull;
        if (version == null) return _fail(item, asked, l10n.playbackError);
        if (version.file case final file?) {
          media = client.streamUrl(file.id);
          access = mediaAccessOf(client);
        } else {
          final content = version.content!;
          media = await client.resolveContent(content.sourceId, content.itemId);
        }
        unawaited(client.markVersionUsed(movieId, version.id));
      } else if (item.url case final url?) {
        media = Uri.parse(url);
        if (!media.isScheme('https')) {
          return _fail(item, asked, l10n.playbackError);
        }
      } else {
        media = client.sharedMediaUrl(item.mediaId!);
        access = mediaAccessOf(client);
      }
    } on ContentException catch (exception) {
      return _fail(item, asked, contentFailureMessage(l10n, exception.failure));
    }

    final navigator = widget.navigator.currentState;
    if (!mounted || asked != _asked || navigator == null) return;
    widget.playback.target?.handle(const StopCommand());
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => PlayerScreen(
            media: media,
            player: createPlayer(),
            title: item.title,
            access: access,
          ),
        ),
      ),
    );
  }

  // The remotes are told too: they asked.
  void _fail(PlayItem item, int asked, String message) {
    if (!mounted || asked != _asked) return;
    widget.messenger.currentState?.showSnackBar(
      SnackBar(content: Text(message)),
    );
    _sent = RendererState(status: PlaybackStatus.error, title: item.title);
    _link?.send('renderer.state', _sent.toJson());
  }

  // Positions change many times a second: only the latest one of each interval
  // is told, and anything else at once.
  void _report() {
    final state = widget.playback.state;
    if (state.status != _sent.status ||
        state.title != _sent.title ||
        state.duration != _sent.duration ||
        state.volume != _sent.volume ||
        state.audioTrack != _sent.audioTrack ||
        state.subtitleTrack != _sent.subtitleTrack ||
        !listEquals(state.audioTracks, _sent.audioTracks) ||
        !listEquals(state.subtitleTracks, _sent.subtitleTracks)) {
      _send();
    } else if (state.position != _sent.position) {
      _positionTimer ??= Timer(RemoteReceiver.positionInterval, _send);
    }
  }

  void _send() {
    _positionTimer?.cancel();
    _positionTimer = null;
    _sent = widget.playback.state;
    _link?.send('renderer.state', _sent.toJson());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
