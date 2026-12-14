import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

final _nas = Uri.parse('https://nas:8421');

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
    certificateOf: network.certificateOf,
    localCore: canRunCore
        ? LocalCore(
            client: network.client(baseUrl: localCoreAddress),
            launcher: ({required bool shared}) async {
              network.hosts['localhost'] = true;
              final process = FakeCoreProcess(
                shared: shared,
                onStop: () => network.hosts.remove('localhost'),
              );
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

  /// What the client keeps once it has paired with the server.
  void paired() {
    final pairing = network.pairingWith('nas');
    store.pairings[pairing.certificate.fingerprint] = pairing;
  }

  Future<PairingFailure?> pair(CoreController core, String code) =>
      core.pair(code: code, deviceName: 'Phone', platform: 'android');

  test('never starts a core for a server on the network', () async {
    paired();
    store.choice = CoreChoice.network(_nas);
    final core = controller();

    await core.load();
    expect(core.status, CoreStatus.failed);

    network.hosts['nas'] = false;
    await core.connect();

    expect(core.status, CoreStatus.connected);
    expect(core.client?.baseUrl, 'https://nas:8421');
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

  test('asks to pair with a server it does not know', () async {
    network.hosts['nas'] = false;
    final core = controller();

    await core.choose(CoreChoice.network(_nas));

    expect(core.status, CoreStatus.needsPairing);
    expect(core.pairingRequest?.serverName, 'nas');
    expect(
      core.pairingRequest?.certificate.fingerprint,
      network.fingerprintOf('nas'),
    );
    expect(core.pairingRequest?.identityChanged, isFalse);
  });

  test('pairs with the code of the server, then remembers it', () async {
    network.hosts['nas'] = false;
    final core = controller();
    await core.choose(CoreChoice.network(_nas));

    expect(await pair(core, '000000'), PairingFailure.wrongCode);
    expect(core.status, CoreStatus.needsPairing);
    expect(await pair(core, '123456'), isNull);

    expect(core.status, CoreStatus.connected);
    expect(core.client?.token, 'token-nas');
    expect(
      store.choice,
      CoreChoice.network(_nas, fingerprint: network.fingerprintOf('nas')),
    );

    final next = controller();
    await next.load();
    expect(next.status, CoreStatus.connected);
  });

  test('warns when a server changes identity, and sends it nothing', () async {
    network.hosts['nas'] = false;
    paired();
    store.choice = CoreChoice.network(
      _nas,
      fingerprint: network.fingerprintOf('nas'),
    );
    network.certificates['nas'] = 'ab' * 32;
    final core = controller();

    await core.load();

    expect(core.status, CoreStatus.needsPairing);
    expect(core.pairingRequest?.identityChanged, isTrue);
  });

  test('asks to pair again once revoked', () async {
    network.hosts['nas'] = false;
    paired();
    final core = controller();
    await core.choose(CoreChoice.network(_nas));
    expect(core.status, CoreStatus.connected);

    network.revoked.add('nas');
    await expectLater(
      core.client!.getMovies(),
      throwsA(isA<CoreUnavailableException>()),
    );
    await pumpEventQueue();

    expect(core.status, CoreStatus.needsPairing);
  });

  PairingLink link({String code = '123456', String? fingerprint}) =>
      PairingLink(
        name: 'Living room',
        hosts: const ['gone', 'nas'],
        port: 8421,
        fingerprint: fingerprint ?? network.fingerprintOf('nas'),
        code: code,
      );

  test('pairs from a QR code, at the address that answers', () async {
    network.hosts['nas'] = false;
    final core = controller();

    expect(
      await core.pairFromLink(link(), deviceName: 'Phone', platform: 'android'),
      isNull,
    );

    expect(core.status, CoreStatus.connected);
    expect(core.client?.baseUrl, 'https://nas:8421');
  });

  test('refuses a QR code whose server shows another certificate', () async {
    network.hosts['nas'] = false;
    final core = controller();

    expect(
      await core.pairFromLink(
        link(fingerprint: 'cd' * 32),
        deviceName: 'Phone',
        platform: 'android',
      ),
      PairingFailure.unreachable,
    );
    expect(store.pairings, isEmpty);
  });

  test('restarts its own core to let other devices connect', () async {
    final core = controller();
    await core.choose(const CoreChoice.thisComputer());
    expect(started.single.shared, isFalse);

    await core.setSharing(true);

    expect(started.map((p) => p.stopped), [true, false]);
    expect(started.last.shared, isTrue);
    expect(store.sharing, isTrue);
    expect(core.status, CoreStatus.connected);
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
      CoreChoice.network(_nas, fingerprint: 'ab' * 32),
      CoreChoice.network(_nas),
      const CoreChoice.thisComputer(),
    ]) {
      await PreferencesCoreChoiceStore().write(choice);
      expect(await PreferencesCoreChoiceStore().read(), choice);
    }
  });

  test('keeps pairings and the sharing setting between launches', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final store = PreferencesCoreChoiceStore();
    final pairing = network.pairingWith('nas');
    expect(await store.readSharing(), isFalse);

    await store.writePairing(pairing);
    await store.writeSharing(true);

    final kept = await PreferencesCoreChoiceStore().readPairing(
      pairing.certificate.fingerprint,
    );
    expect(kept?.token, 'token-nas');
    expect(kept?.certificate.pem, pairing.certificate.pem);
    expect(await PreferencesCoreChoiceStore().readSharing(), isTrue);
  });
}
