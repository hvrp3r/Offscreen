import 'dart:async';
import 'dart:io';

import 'package:offscreen_api/offscreen_api.dart';

/// Where the core of this computer answers.
const localCoreAddress = 'http://localhost:8420';

abstract interface class CoreProcess {
  /// Completes when the process ends.
  Future<void> get exited;

  Future<void> stop();
}

/// Starts a core, which other devices can reach when [shared].
typedef CoreLauncher = Future<CoreProcess> Function({required bool shared});

/// The core of this computer: the one that already runs, or the bundled one.
class LocalCore {
  LocalCore({
    required this.client,
    this.launcher,
    this.startTimeout = const Duration(seconds: 30),
    this.pollInterval = const Duration(milliseconds: 200),
  });

  final OffscreenApiClient client;

  /// Null when no core is bundled, as in a development run.
  final CoreLauncher? launcher;

  final Duration startTimeout;
  final Duration pollInterval;

  CoreProcess? _process;
  Future<ServerHealth?>? _pending;
  bool _shared = false;
  bool _processShared = false;
  int _generation = 0;

  /// Returns the health of the core, starting it if needed, or null if none
  /// answers. A core started here is restarted when [shared] changes; one that
  /// was already running keeps its own setting.
  Future<ServerHealth?> ensureRunning({bool shared = false}) {
    if (shared != _shared) {
      _shared = shared;
      _generation++;
      _pending = null;
    }
    final pending = _pending;
    if (pending != null) return pending;

    late final Future<ServerHealth?> attempt;
    attempt = _ensureRunning(_generation, shared).whenComplete(() {
      if (identical(_pending, attempt)) _pending = null;
    });
    return _pending = attempt;
  }

  /// Stops the core if it was started here, and only then.
  Future<void> stop() {
    _generation++;
    _pending = null;
    return _stopProcess();
  }

  Future<ServerHealth?> _ensureRunning(int generation, bool shared) async {
    if (_process != null && _processShared != shared) await _stopProcess();
    final running = await client.checkHealth();
    final launch = launcher;
    if (running != null || launch == null) return running;
    if (generation != _generation) return null;

    await _stopProcess();
    final CoreProcess process;
    try {
      process = await launch(shared: shared);
    } on Exception {
      return null;
    }
    if (generation != _generation) {
      await process.stop();
      return null;
    }
    _process = process;
    _processShared = shared;

    var gaveUp = false;
    unawaited(process.exited.then((_) => gaveUp = true));
    final timeout = Timer(startTimeout, () => gaveUp = true);
    try {
      while (!gaveUp && generation == _generation) {
        await Future<void>.delayed(pollInterval);
        final health = await client.checkHealth();
        if (health != null) return health;
      }
    } finally {
      timeout.cancel();
    }

    if (identical(_process, process)) await _stopProcess();
    return null;
  }

  Future<void> _stopProcess() async {
    final process = _process;
    _process = null;
    await process?.stop();
  }
}

/// Starts the core installed beside the client, or returns null if there is
/// none. The installers put the client in `tv/` and the core in `core/`.
CoreLauncher? bundledCoreLauncher({String? clientExecutable}) {
  final install = File(clientExecutable ?? Platform.resolvedExecutable)
      .parent
      .parent;
  final name = Platform.isWindows ? 'offscreen-core.exe' : 'offscreen-core';
  final core = File.fromUri(install.uri.resolve('core/$name'));
  if (!core.existsSync()) return null;

  return ({required bool shared}) async {
    final process = await Process.start(
      core.path,
      const [],
      // The core reads appsettings.json from its working directory.
      workingDirectory: core.parent.path,
      // Environment variables override every other setting of the core.
      environment: {
        'OFFSCREEN_SERVER__LISTEN': shared ? 'Network' : 'Loopback',
        'OFFSCREEN_SERVER__PORT': '8420',
        'OFFSCREEN_SERVER__SECUREPORT': '8421',
        // The TV shows the codes. The web page is for a server without one.
        'OFFSCREEN_SERVER__WEBADMIN': 'false',
        'OFFSCREEN_SERVER__STOPONINPUTCLOSE': 'true',
      },
    );
    return _BundledCoreProcess(process);
  };
}

class _BundledCoreProcess implements CoreProcess {
  _BundledCoreProcess(this._process) : exited = _process.exitCode {
    // A full pipe would block the core.
    _process.stdout.drain<void>().ignore();
    _process.stderr.drain<void>().ignore();
    _process.stdin.done.ignore();
  }

  final Process _process;

  @override
  final Future<void> exited;

  @override
  Future<void> stop() async {
    // The core shuts down when its input closes.
    try {
      await _process.stdin.close();
    } on Exception {
      // It has already exited.
    }
    await _process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _process.kill();
        return _process.exitCode;
      },
    );
  }
}
