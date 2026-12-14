import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// The self-signed certificate of a server, pinned when a client pairs.
class ServerCertificate {
  const ServerCertificate({required this.fingerprint, required this.pem});

  factory ServerCertificate.of(X509Certificate certificate) =>
      ServerCertificate(
        fingerprint: sha256.convert(certificate.der).toString(),
        pem: certificate.pem,
      );

  /// The name the core puts in its certificate, verified instead of the address.
  static const name = 'offscreen';

  /// SHA-256 of the certificate, in hexadecimal.
  final String fingerprint;

  final String pem;

  /// The part of the fingerprint short enough to compare between two screens.
  String get securityCode => securityCodeOf(fingerprint);
}

String securityCodeOf(String fingerprint) {
  final short = fingerprint.substring(0, 16).toUpperCase();
  return [for (var i = 0; i < 16; i += 4) short.substring(i, i + 4)].join(' ');
}

/// Reads the certificate a server presents, without sending it anything.
/// Returns null if none answers.
Future<ServerCertificate?> fetchServerCertificate(
  Uri address, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  try {
    // Nothing is trusted yet: the user or a stored pairing decides afterwards.
    final socket = await SecureSocket.connect(
      address.host,
      address.port,
      timeout: timeout,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
    );
    final certificate = socket.peerCertificate;
    socket.destroy();
    return certificate == null ? null : ServerCertificate.of(certificate);
  } on IOException {
    return null;
  }
}

/// A client that only talks to the server holding the pinned certificate.
http.Client pinnedHttpClient(String fingerprint) =>
    IOClient(pinnedDartClient(fingerprint));

/// The `dart:io` client behind [pinnedHttpClient].
HttpClient pinnedDartClient(String fingerprint) {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..findProxy = ((_) => 'DIRECT');
  client.connectionFactory = (url, proxyHost, proxyPort) async {
    if (url.scheme != 'https') {
      throw const HandshakeException(
        'A pinned server is only reached by HTTPS.',
      );
    }
    final task = await SecureSocket.startConnect(
      url.host,
      url.port,
      context: SecurityContext(withTrustedRoots: false),
      onBadCertificate: (_) => true,
    );
    // Checked here, on the certificate of the server itself and before anything
    // is sent, rather than on whichever certificate of a chain fails to verify.
    final socket = task.socket.then((socket) {
      final certificate = socket.peerCertificate;
      if (certificate != null &&
          ServerCertificate.of(certificate).fingerprint == fingerprint) {
        return socket;
      }
      socket.destroy();
      throw const HandshakeException('This is not the pinned certificate.');
    });
    return ConnectionTask.fromSocket<Socket>(socket, task.cancel);
  };
  return client;
}
