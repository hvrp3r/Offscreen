import 'package:flutter/foundation.dart';
import 'package:offscreen_api/offscreen_api.dart';

import 'core_choice.dart';
import 'local_core.dart';
import 'server_discovery.dart';

enum CoreStatus { loading, unset, connecting, needsPairing, connected, failed }

typedef ApiClientFactory =
    OffscreenApiClient Function({
      required String baseUrl,
      ServerCertificate? certificate,
      String? token,
    });

typedef CertificateFetcher = Future<ServerCertificate?> Function(Uri address);

/// The server that asks this client to pair.
class PairingRequest {
  const PairingRequest({
    required this.address,
    required this.certificate,
    required this.serverName,
    required this.identityChanged,
  });

  final Uri address;
  final ServerCertificate certificate;
  final String serverName;

  /// The address answers with another certificate than it used to.
  final bool identityChanged;
}

/// The connection of a client to the core the user chose.
class CoreController extends ChangeNotifier {
  CoreController({
    required this.store,
    required this.clientFor,
    this.localCore,
    this.certificateOf = fetchServerCertificate,
    this.discover = discoverServers,
  });

  final CoreChoiceStore store;
  final ApiClientFactory clientFor;

  /// Null on devices that cannot run a core.
  final LocalCore? localCore;

  final CertificateFetcher certificateOf;
  final ServerDiscovery discover;

  CoreStatus _status = CoreStatus.loading;
  CoreChoice? _choice;
  OffscreenApiClient? _client;
  PairingRequest? _pairingRequest;
  bool _localAccess = true;
  bool _sharing = false;
  int _revision = 0;
  int _attempt = 0;
  bool _disposed = false;

  CoreStatus get status => _status;

  CoreChoice? get choice => _choice;

  /// The client of the last core that answered.
  OffscreenApiClient? get client => _client;

  /// Set while [status] is [CoreStatus.needsPairing].
  PairingRequest? get pairingRequest => _pairingRequest;

  /// Whether the core is on this machine, which managing devices requires.
  bool get localAccess => _localAccess;

  /// Whether the core of this computer lets other devices connect.
  bool get sharing => _sharing;

  /// Changes at each successful connection, to reload what was fetched.
  int get revision => _revision;

  Future<void> load() async {
    CoreChoice? saved;
    try {
      saved = await store.read();
      _sharing = await store.readSharing();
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
    // Choosing the current server again must not forget which one it was.
    _choice =
        choice.fingerprint == null && choice.address == _choice?.address
        ? _choice ?? choice
        : choice;
    await _save();
    await connect();
  }

  Future<void> connect() async {
    final choice = _choice;
    if (choice == null || _disposed) return;
    final attempt = ++_attempt;
    bool superseded() => attempt != _attempt || _disposed;
    _pairingRequest = null;
    _setStatus(CoreStatus.connecting);

    final address = choice.address;
    if (address == null) {
      final core = localCore!;
      final health = await core.ensureRunning(shared: _sharing);
      if (superseded()) return;
      health == null
          ? _setStatus(CoreStatus.failed)
          : _connected(core.client, health);
      return;
    }

    await localCore?.stop();
    ServerCertificate? certificate;
    Pairing? pairing;
    var changed = false;
    if (address.scheme == 'https') {
      certificate = await certificateOf(address);
      if (superseded()) return;
      if (certificate == null) {
        _setStatus(CoreStatus.failed);
        return;
      }
      changed =
          choice.fingerprint != null &&
          choice.fingerprint != certificate.fingerprint;
      if (!changed) {
        pairing = await store.readPairing(certificate.fingerprint);
      }
    }

    final client = clientFor(
      baseUrl: '$address',
      certificate: certificate,
      token: pairing?.token,
    );
    final health = await client.checkHealth();
    if (superseded()) return;

    if (health == null || (certificate == null && !health.authorized)) {
      _setStatus(CoreStatus.failed);
    } else if (health.authorized) {
      if (certificate != null &&
          choice.fingerprint != certificate.fingerprint) {
        _choice = CoreChoice.network(
          address,
          fingerprint: certificate.fingerprint,
        );
        await _save();
        if (superseded()) return;
      }
      _connected(client, health);
    } else {
      _pairingRequest = PairingRequest(
        address: address,
        certificate: certificate!,
        serverName: health.name,
        identityChanged: changed,
      );
      _setStatus(CoreStatus.needsPairing);
    }
  }

  /// Pairs with the server of [pairingRequest], with the code it shows.
  /// Returns why it failed, or null.
  Future<PairingFailure?> pair({
    required String code,
    required String deviceName,
    required String platform,
  }) async {
    final request = _pairingRequest;
    if (request == null) return PairingFailure.unknown;
    final attempt = _attempt;

    final String token;
    try {
      // The certificate the user compared, not whatever answers now.
      token = await clientFor(
        baseUrl: '${request.address}',
        certificate: request.certificate,
      ).pair(code: code, name: deviceName, platform: platform);
    } on PairingException catch (exception) {
      return exception.failure;
    }
    if (attempt != _attempt || _disposed) return null;

    await _remember(request.address, request.certificate, token);
    await connect();
    return null;
  }

  /// Pairs with the server of a scanned QR code, which carries its certificate
  /// and a code. Returns why it failed, or null.
  Future<PairingFailure?> pairFromLink(
    PairingLink link, {
    required String deviceName,
    required String platform,
  }) async {
    for (final host in link.hosts) {
      final address = Uri(scheme: 'https', host: host, port: link.port);
      final certificate = await certificateOf(address);
      if (certificate == null || certificate.fingerprint != link.fingerprint) {
        continue;
      }

      final String token;
      try {
        token = await clientFor(
          baseUrl: '$address',
          certificate: certificate,
        ).pair(code: link.code, name: deviceName, platform: platform);
      } on PairingException catch (exception) {
        return exception.failure;
      }
      if (_disposed) return null;

      await _remember(address, certificate, token);
      await connect();
      return null;
    }
    return PairingFailure.unreachable;
  }

  /// Lets other devices connect to the core of this computer, or stops.
  Future<void> setSharing(bool shared) async {
    _sharing = shared;
    try {
      await store.writeSharing(shared);
    } on Exception catch (exception) {
      debugPrint('The setting could not be saved: $exception');
    }

    // The status stays the same, to keep the screen that asked for it.
    final core = localCore;
    if (core == null || _choice?.isThisComputer != true) return;
    final attempt = _attempt;
    final health = await core.ensureRunning(shared: shared);
    if (attempt != _attempt || _disposed) return;
    health == null ? _setStatus(CoreStatus.failed) : notifyListeners();
  }

  /// Whether an Offscreen core answers at [address].
  Future<bool> answers(Uri address) async {
    ServerCertificate? certificate;
    if (address.scheme == 'https') {
      certificate = await certificateOf(address);
      if (certificate == null) return false;
    }
    final client = clientFor(baseUrl: '$address', certificate: certificate);
    return await client.checkHealth() != null;
  }

  /// The first address of a discovered server that answers with the
  /// certificate it announced, or null.
  Future<Uri?> locate(DiscoveredServer server) async {
    for (final host in server.hosts) {
      final address = Uri(scheme: 'https', host: host, port: server.port);
      final certificate = await certificateOf(address);
      if (certificate?.fingerprint == server.fingerprint) return address;
    }
    return null;
  }

  Future<void> shutDown() async => localCore?.stop();

  Future<void> _remember(
    Uri address,
    ServerCertificate certificate,
    String token,
  ) async {
    _choice = CoreChoice.network(address, fingerprint: certificate.fingerprint);
    try {
      await store.writePairing(
        Pairing(certificate: certificate, token: token),
      );
    } on Exception catch (exception) {
      debugPrint('The pairing could not be saved: $exception');
    }
    await _save();
  }

  Future<void> _save() async {
    try {
      await store.write(_choice!);
    } on Exception catch (exception) {
      debugPrint('The server choice could not be saved: $exception');
    }
  }

  void _connected(OffscreenApiClient client, ServerHealth health) {
    _client = client;
    _localAccess = health.local;
    _revision++;
    // A device revoked while connected is asked to pair again.
    client.onUnpaired = () {
      client.onUnpaired = null;
      if (identical(_client, client) && _status == CoreStatus.connected) {
        connect();
      }
    };
    _setStatus(CoreStatus.connected);
  }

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
