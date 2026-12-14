import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

import 'fakes.dart';

void main() {
  late FakeNetwork network;
  late List<FakeCoreProcess> started;

  setUp(() {
    network = FakeNetwork();
    started = [];
  });

  LocalCore localCore({CoreLauncher? launcher}) => LocalCore(
    client: network.client(baseUrl: localCoreAddress),
    launcher: launcher,
    startTimeout: const Duration(milliseconds: 100),
    pollInterval: const Duration(milliseconds: 1),
  );

  /// A core that answers once started, unless it is told not to.
  CoreLauncher launcher({bool answers = true, bool exits = false}) =>
      ({required bool shared}) async {
        final process = FakeCoreProcess(shared: shared);
        started.add(process);
        if (answers) network.hosts['localhost'] = true;
        if (exits) process.exit();
        return process;
      };

  test('uses the core that already runs and leaves it running', () async {
    network.hosts['localhost'] = true;
    final core = localCore(launcher: launcher());

    expect(await core.ensureRunning(), isNotNull);
    await core.stop();

    expect(started, isEmpty);
  });

  test('starts the bundled core, then stops it', () async {
    final core = localCore(launcher: launcher());

    expect(await core.ensureRunning(), isNotNull);
    expect(started.single.stopped, isFalse);
    await core.stop();

    expect(started.single.stopped, isTrue);
  });

  test('does not start the core it started twice', () async {
    final core = localCore(launcher: launcher());

    await Future.wait([core.ensureRunning(), core.ensureRunning()]);
    await core.ensureRunning();
    await core.stop();

    expect(started.single.stopped, isTrue);
  });

  test('without a bundled core, only asks localhost', () async {
    expect(await localCore().ensureRunning(), isNull);
  });

  test('gives up on a core that never answers, and stops it', () async {
    final core = localCore(launcher: launcher(answers: false));

    expect(await core.ensureRunning(), isNull);

    expect(started.single.stopped, isTrue);
  });

  test('gives up on a core that exits', () async {
    final core = localCore(launcher: launcher(answers: false, exits: true));

    expect(await core.ensureRunning(), isNull);
  });

  test('reports a core that cannot be started', () async {
    final core = localCore(
      launcher: ({required bool shared}) async =>
          throw const ProcessException('offscreen-core', []),
    );

    expect(await core.ensureRunning(), isNull);
  });

  test('stops a core whose start is abandoned', () async {
    final core = localCore(launcher: launcher(answers: false));

    final health = core.ensureRunning();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await core.stop();

    expect(await health, isNull);
    expect(started.single.stopped, isTrue);
  });

  test('finds the core installed beside the client', () async {
    final install = Directory.systemTemp.createTempSync('offscreen-install-');
    addTearDown(() => install.deleteSync(recursive: true));
    final client = File.fromUri(install.uri.resolve('tv/offscreen_tv'))
      ..createSync(recursive: true);

    expect(bundledCoreLauncher(clientExecutable: client.path), isNull);

    final name = Platform.isWindows ? 'offscreen-core.exe' : 'offscreen-core';
    File.fromUri(install.uri.resolve('core/$name')).createSync(recursive: true);

    expect(bundledCoreLauncher(clientExecutable: client.path), isNotNull);
  });
}
