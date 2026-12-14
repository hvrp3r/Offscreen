import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

/// Servers that answer the health check and pair, by host.
class FakeNetwork {
  /// Whether each reachable host sees the client as local.
  final hosts = <String, bool>{};

  /// The certificate of a host, when it is not the one derived from its name.
  final certificates = <String, String>{};

  /// The hosts that revoked the clients they had paired.
  final revoked = <String>{};

  String pairingCode = '123456';

  String fingerprintOf(String host) =>
      certificates[host] ?? host.codeUnitAt(0).toRadixString(16) * 32;

  Pairing pairingWith(String host) => Pairing(
    certificate: ServerCertificate(
      fingerprint: fingerprintOf(host),
      pem: 'certificate of $host',
    ),
    token: 'token-$host',
  );

  Future<ServerCertificate?> certificateOf(Uri address) async =>
      hosts.containsKey(address.host)
      ? pairingWith(address.host).certificate
      : null;

  OffscreenApiClient client({
    required String baseUrl,
    ServerCertificate? certificate,
    String? token,
  }) => OffscreenApiClient(
    baseUrl: baseUrl,
    certificate: certificate,
    token: token,
    httpClient: MockClient((request) async {
      final host = request.url.host;
      final local = hosts[host];
      if (local == null ||
          (certificate != null &&
              certificate.fingerprint != fingerprintOf(host))) {
        throw http.ClientException('refused');
      }
      final authorized =
          local ||
          (!revoked.contains(host) &&
              request.headers['authorization'] == 'Bearer token-$host');

      if (request.url.path.endsWith('/health')) {
        return http.Response(
          jsonEncode({
            'status': 'ok',
            'version': '0.1.0',
            'local': local,
            'authorized': authorized,
            'name': host,
          }),
          200,
        );
      }
      if (request.url.path.endsWith('/pairing')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (body['code'] != pairingCode) {
          return http.Response('{"error":"wrongCode"}', 403);
        }
        revoked.remove(host);
        return http.Response('{"token":"token-$host"}', 201);
      }
      return http.Response('[]', authorized ? 200 : 401);
    }),
  );
}

class FakeCoreProcess implements CoreProcess {
  FakeCoreProcess({this.shared = false, this.onStop});

  final bool shared;

  /// What goes away with the process, such as its address.
  final void Function()? onStop;
  final _exit = Completer<void>();
  bool stopped = false;

  void exit() {
    if (!_exit.isCompleted) _exit.complete();
  }

  @override
  Future<void> get exited => _exit.future;

  @override
  Future<void> stop() async {
    stopped = true;
    onStop?.call();
    exit();
  }
}

class MemoryStore implements CoreChoiceStore {
  MemoryStore([this.choice]);

  CoreChoice? choice;
  bool sharing = false;
  final pairings = <String, Pairing>{};

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;

  @override
  Future<bool> readSharing() async => sharing;

  @override
  Future<void> writeSharing(bool shared) async => sharing = shared;

  @override
  Future<Pairing?> readPairing(String fingerprint) async =>
      pairings[fingerprint];

  @override
  Future<void> writePairing(Pairing pairing) async =>
      pairings[pairing.certificate.fingerprint] = pairing;
}
