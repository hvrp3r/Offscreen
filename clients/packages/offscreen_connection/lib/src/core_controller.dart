import 'package:flutter/foundation.dart';
import 'package:offscreen_api/offscreen_api.dart';

import 'core_choice.dart';
import 'local_core.dart';

enum CoreStatus { loading, unset, connecting, connected, failed }

/// The connection of a client to the core the user chose.
class CoreController extends ChangeNotifier {
  CoreController({
    required this.store,
    required this.clientFor,
    this.localCore,
  });

  final CoreChoiceStore store;
  final OffscreenApiClient Function(String baseUrl) clientFor;

  /// Null on devices that cannot run a core.
  final LocalCore? localCore;

  CoreStatus _status = CoreStatus.loading;
  CoreChoice? _choice;
  OffscreenApiClient? _client;
  bool _localAccess = true;
  int _revision = 0;
  int _attempt = 0;
  bool _disposed = false;

  CoreStatus get status => _status;

  CoreChoice? get choice => _choice;

  /// The client of the last core that answered.
  OffscreenApiClient? get client => _client;

  /// Whether the core is on this machine, which some operations require.
  bool get localAccess => _localAccess;

  /// Changes at each successful connection, to reload what was fetched.
  int get revision => _revision;

  Future<void> load() async {
    CoreChoice? saved;
    try {
      saved = await store.read();
    } on Exception catch (exception) {
      debugPrint('The server choice could not be read: $exception');
    }
    if (_attempt != 0 || _disposed) return;

    if (saved == null || (saved.isThisComputer && localCore == null)) {
      _setStatus(CoreStatus.unset);
      return;
    }
    _choice = saved;
    await connect();
  }

  Future<void> choose(CoreChoice choice) async {
    _choice = choice;
    try {
      await store.write(choice);
    } on Exception catch (exception) {
      debugPrint('The server choice could not be saved: $exception');
    }
    await connect();
  }

  Future<void> connect() async {
    final choice = _choice;
    if (choice == null || _disposed) return;
    final attempt = ++_attempt;
    _setStatus(CoreStatus.connecting);

    final OffscreenApiClient client;
    final ServerHealth? health;
    final address = choice.address;
    if (address == null) {
      final core = localCore!;
      client = core.client;
      health = await core.ensureRunning();
    } else {
      await localCore?.stop();
      client = clientFor('$address');
      health = await client.checkHealth();
    }
    if (attempt != _attempt || _disposed) return;

    if (health == null) {
      _setStatus(CoreStatus.failed);
      return;
    }
    _client = client;
    _localAccess = health.local;
    _revision++;
    _setStatus(CoreStatus.connected);
  }

  /// Whether an Offscreen core answers at [address].
  Future<bool> answers(Uri address) async =>
      await clientFor('$address').checkHealth() != null;

  Future<void> shutDown() async => localCore?.stop();

  void _setStatus(CoreStatus status) {
    _status = status;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
