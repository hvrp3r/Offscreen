import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_player/offscreen_player.dart';
import 'package:offscreen_tv/main.dart';
import 'package:offscreen_tv/src/player_screen.dart';

import 'fake_api_client.dart';
import 'fake_events.dart';
import 'fake_player.dart';

class _Tv {
  final sockets = <FakeEventSocket>[];
  final players = <FakePlayer>[];

  FakeEventSocket get socket => sockets.last;
  FakePlayer get player => players.last;
  Map<String, dynamic> get state => socket.payloads('renderer.state').last;

  Future<void> start(WidgetTester tester, {Uri? media}) async {
    await tester.pumpWidget(
      OffscreenTvApp(
        apiClient: fakeApiClient(
          recent: sampleRecent,
          movies: sampleMovies,
          movieDetail: sampleMovieDetail,
          eventConnector: (_, _, _) async {
            final socket = FakeEventSocket();
            sockets.add(socket);
            return socket;
          },
        ),
        initialMedia: media,
        playerFactory: () {
          final player = FakePlayer();
          players.add(player);
          return player;
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> receive(WidgetTester tester, RendererCommand command) async {
    socket.command(command);
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, NavigationKey key) =>
      receive(tester, NavigateCommand(key));
}

String? _focused() => FocusManager.instance.primaryFocus?.debugLabel;

void main() {
  testWidgets('registers as a player, with nothing playing', (tester) async {
    final tv = _Tv();
    await tv.start(tester);

    expect(tv.socket.sent.first['type'], 'renderer.register');
    expect(tv.socket.payloads('renderer.register').single['name'], isNotEmpty);
    expect(tv.state['status'], 'idle');
  });

  testWidgets('the arrows of a remote move the focus, and back returns', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester);
    expect(_focused(), 'rail-0');

    await tv.press(tester, NavigationKey.down);
    expect(_focused(), 'rail-1');

    await tv.press(tester, NavigationKey.select);
    expect(find.text('Movies'), findsOneWidget);

    await tv.press(tester, NavigationKey.right);
    expect(_focused(), isNot(startsWith('rail-')));

    await tv.press(tester, NavigationKey.back);
    expect(_focused(), 'rail-1');
  });

  testWidgets(
    'a remote moves the focus while the window is not the active one',
    (tester) async {
      final tv = _Tv();
      await tv.start(tester);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      await tv.press(tester, NavigationKey.down);

      expect(_focused(), 'rail-1');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('tells what plays, at once for a change and then by interval', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester, media: Uri.parse('https://example.org/sintel.mp4'));
    const playing = PlaybackState(
      playing: true,
      position: Duration(seconds: 5),
      duration: Duration(minutes: 14),
    );

    tv.player.emit(playing);
    await tester.pump();
    expect(tv.state['status'], 'playing');
    expect(tv.state['positionMs'], 5000);
    expect(tv.state['durationMs'], 840000);
    final told = tv.socket.payloads('renderer.state').length;

    tv.player.emit(playing.copyWith(position: const Duration(seconds: 6)));
    tv.player.emit(playing.copyWith(position: const Duration(seconds: 7)));
    await tester.pump();
    expect(tv.socket.payloads('renderer.state'), hasLength(told));

    await tester.pump(const Duration(seconds: 1));
    expect(tv.state['positionMs'], 7000);

    tv.player.emit(playing.copyWith(playing: false));
    await tester.pump();
    expect(tv.state['status'], 'paused');
  });

  testWidgets('a remote drives the player on screen', (tester) async {
    final tv = _Tv();
    await tv.start(tester, media: Uri.parse('https://example.org/sintel.mp4'));
    tv.player.emit(
      const PlaybackState(
        playing: true,
        position: Duration(seconds: 30),
        duration: Duration(minutes: 14),
        volume: 50,
      ),
    );
    await tester.pumpAndSettle();
    tv.player.calls.clear();

    await tv.receive(tester, const PauseCommand());
    await tv.receive(tester, const PlayCommand());
    await tv.receive(tester, const PlayPauseCommand());
    await tv.receive(tester, const SeekCommand(Duration(seconds: 90)));
    await tv.receive(tester, const SeekByCommand(Duration(seconds: -10)));
    await tv.receive(tester, const VolumeCommand(20));
    await tv.receive(tester, const VolumeByCommand(10));
    await tv.press(tester, NavigationKey.right);
    await tv.press(tester, NavigationKey.select);

    expect(tv.player.calls, [
      'pause',
      'play',
      'playOrPause',
      'seek 90',
      'seek 20',
      'volume 20.0',
      'volume 60.0',
      'seek 40',
      'playOrPause',
    ]);
  });

  testWidgets('stop and back both leave the player', (tester) async {
    for (final command in const [
      StopCommand(),
      NavigateCommand(NavigationKey.back),
    ]) {
      final tv = _Tv();
      await tv.start(tester, media: Uri.parse('https://example.org/a.mp4'));
      expect(find.byType(PlayerScreen), findsOneWidget);

      await tv.receive(tester, command);

      expect(find.byType(PlayerScreen), findsNothing);
      expect(tv.player.disposed, isTrue);
      expect(tv.state['status'], 'idle');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a playback command without a player does nothing', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester);

    await tv.receive(tester, const PlayPauseCommand());
    await tv.receive(tester, const StopCommand());

    expect(tester.takeException(), isNull);
    expect(find.text('Big Buck Bunny'), findsWidgets);
  });

  testWidgets('tells the tracks and changes them on request', (tester) async {
    final tv = _Tv();
    await tv.start(tester, media: Uri.parse('https://example.org/a.mkv'));
    tv.player.emit(
      const PlaybackState(
        playing: true,
        duration: Duration(minutes: 1),
        audioTracks: [PlayerTrack('1', language: 'eng')],
        subtitleTracks: [PlayerTrack('1', title: 'Signs', language: 'fre')],
        audioTrack: '1',
        subtitleTrack: 'no',
      ),
    );
    await tester.pumpAndSettle();

    expect(tv.state['audioTracks'], [
      {'id': '1', 'language': 'eng'},
    ]);
    expect(tv.state['subtitleTracks'], [
      {'id': '1', 'title': 'Signs', 'language': 'fre'},
    ]);
    expect(tv.state['subtitleTrack'], 'no');

    tv.player.calls.clear();
    await tv.receive(tester, const SubtitleTrackCommand('1'));
    await tv.receive(tester, const AudioTrackCommand('1'));

    expect(tv.player.calls, ['subtitle 1', 'audio 1']);
  });

  testWidgets('a media that reached its end is finished despite an error', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester, media: Uri.parse('https://example.org/a.mkv'));

    tv.player.emit(const PlaybackState(error: 'cannot open'));
    await tester.pumpAndSettle();
    expect(tv.state['status'], 'error');

    tv.player.emit(
      const PlaybackState(
        completed: true,
        duration: Duration(minutes: 1),
        position: Duration(minutes: 1),
        error: 'a read failed on the way',
      ),
    );
    await tester.pumpAndSettle();
    expect(tv.state['status'], 'ended');
  });

  testWidgets('the music player is driven, and keeps its own queue', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester);
    unawaited(
      MusicPlayerScreen.open(
        tester.element(find.byType(Scaffold).first),
        fakeApiClient(),
        const [
          Track(id: 1, title: 'First', fileId: 21),
          Track(id: 2, title: 'Second', fileId: 22),
        ],
      ),
    );
    await tester.pumpAndSettle();
    const minute = Duration(minutes: 1);
    tv.player.emit(const PlaybackState(playing: true, duration: minute));
    await tester.pumpAndSettle();
    expect(tv.state['title'], 'First');
    expect(tv.state['status'], 'playing');

    tv.player.calls.clear();
    await tv.receive(tester, const PauseCommand());
    await tv.receive(tester, const SeekByCommand(Duration(seconds: 10)));
    await tv.receive(tester, const VolumeCommand(40));
    expect(tv.player.calls, ['pause', 'seek 10', 'volume 40.0']);

    final statuses = tv.socket.payloads('renderer.state').length;
    tv.player.emitLate(
      const PlaybackState(duration: minute, position: minute),
      const PlaybackState(completed: true, duration: minute),
    );
    await tester.pumpAndSettle();
    tv.player.emit(const PlaybackState(playing: true, duration: minute));
    await tester.pumpAndSettle();
    expect(
      tv.socket
          .payloads('renderer.state')
          .skip(statuses)
          .map((s) => s['status']),
      isNot(contains('ended')),
    );
    expect(tv.state['title'], 'Second');

    tv.player.emit(const PlaybackState(completed: true, duration: minute));
    await tester.pumpAndSettle();
    expect(tv.state['status'], 'ended');

    await tv.receive(tester, const StopCommand());
    expect(find.byType(MusicPlayerScreen), findsNothing);
    expect(tv.state['status'], 'idle');
  });

  testWidgets('starts what a remote asks for, in place of what played', (
    tester,
  ) async {
    final tv = _Tv();
    await tv.start(tester);

    await tv.receive(
      tester,
      const OpenCommand(PlayItem.movie(1, title: 'Big Buck Bunny')),
    );

    expect(tv.player.calls, ['open http://localhost:9090/api/v1/stream/7']);
    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(tv.state['title'], 'Big Buck Bunny');

    final first = tv.player;
    await tv.receive(
      tester,
      const OpenCommand(
        PlayItem.link('https://example.org/a.mp4', title: 'A link'),
      ),
    );

    expect(first.disposed, isTrue);
    expect(tv.player.calls, ['open https://example.org/a.mp4']);
    expect(find.byType(PlayerScreen), findsOneWidget);

    await tv.receive(tester, const OpenCommand(PlayItem.shared('song')));

    expect(tv.player.calls, [
      'open http://localhost:9090/api/v1/shared-media/song',
    ]);
  });

  testWidgets('says when it cannot play what was asked', (tester) async {
    final tv = _Tv();
    await tv.start(tester);

    for (final item in const [
      PlayItem.link('http://example.org/a.mp4', title: 'Not safe'),
      PlayItem.movie(1, versionId: 99, title: 'Gone'),
    ]) {
      await tv.receive(tester, OpenCommand(item));

      expect(tv.players, isEmpty);
      expect(tv.state['status'], 'error');
      expect(tv.state['title'], item.title);
      expect(find.text('This media cannot be played.'), findsOneWidget);
      tester
          .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
          .removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('registers again after losing the server', (tester) async {
    final tv = _Tv();
    await tv.start(tester);

    tv.socket.drop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(tv.sockets, hasLength(2));
    expect(tv.socket.sent.first['type'], 'renderer.register');
  });
}
