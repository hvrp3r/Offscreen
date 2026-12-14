import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

final _nas = Uri.parse('http://nas:8420');

void main() {
  late FakeNetwork network;
  late MemoryStore store;
  late List<FakeCoreProcess> started;

  setUp(() {
    network = FakeNetwork();
    store = MemoryStore();
    started = [];
  });

  CoreController controller({bool canRunCore = true}) => CoreController(
    store: store,
    clientFor: network.client,
    localCore: canRunCore
        ? LocalCore(
            client: network.client(localCoreAddress),
            launcher: () async {
              network.hosts['localhost'] = true;
              final process = FakeCoreProcess();
              started.add(process);
              return process;
            },
            pollInterval: const Duration(milliseconds: 1),
          )
        : null,
  );

  test('asks for a choice at first launch', () async {
    final core = controller();

    await core.load();

    expect(core.status, CoreStatus.unset);
    expect(started, isEmpty);
  });

  test('saves the choice and starts the core of this computer', () async {
    final core = controller();

    await core.choose(const CoreChoice.thisComputer());

    expect(store.choice, const CoreChoice.thisComputer());
    expect(core.status, CoreStatus.connected);
    expect(core.localAccess, isTrue);
    expect(started, hasLength(1));
  });

  test('never starts a core for a server on the network', () async {
    store.choice = CoreChoice.network(_nas);
    final core = controller();

    await core.load();
    expect(core.status, CoreStatus.failed);

    network.hosts['nas'] = false;
    await core.connect();

    expect(core.status, CoreStatus.connected);
    expect(core.client?.baseUrl, 'http://nas:8420');
    expect(core.localAccess, isFalse);
    expect(started, isEmpty);
  });

  test('stops the core it started when the choice changes', () async {
    network.hosts['nas'] = false;
    final core = controller();
    await core.choose(const CoreChoice.thisComputer());

    await core.choose(CoreChoice.network(_nas));

    expect(started.single.stopped, isTrue);
  });

  test('ignores a saved choice it cannot honor', () async {
    store.choice = const CoreChoice.thisComputer();
    final core = controller(canRunCore: false);

    await core.load();

    expect(core.status, CoreStatus.unset);
  });

  test('keeps the choice between launches', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    expect(await PreferencesCoreChoiceStore().read(), isNull);

    for (final choice in [
      CoreChoice.network(_nas),
      const CoreChoice.thisComputer(),
    ]) {
      await PreferencesCoreChoiceStore().write(choice);
      expect(await PreferencesCoreChoiceStore().read(), choice);
    }
  });
}
