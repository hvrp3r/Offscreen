import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'windows_root_certificates.dart';

const _linuxBundles = [
  '/etc/ssl/certs/ca-certificates.crt',
  '/etc/pki/tls/certs/ca-bundle.crt',
  '/etc/ssl/ca-bundle.pem',
  '/etc/pki/tls/cacert.pem',
  '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',
];

/// The file of the authorities this system trusts, for libmpv to read. Without
/// one, libmpv relies on what its TLS library reads by itself, if anything.
Future<File?> systemAuthorities(Directory directory) async {
  if (Platform.isWindows) {
    // The libmpv build embeds Mbed TLS, which reads no store of Windows.
    final certificates = windowsRootCertificates().where(usesCommonAlgorithms);
    return File('${directory.path}/authorities.pem')
        .writeAsString(certificates.map(_pem).join(), flush: true);
  }
  if (Platform.isLinux) {
    // FFmpeg reads the system store by itself with GnuTLS, not with OpenSSL.
    for (final path in _linuxBundles) {
      final bundle = File(path);
      if (await bundle.exists()) return bundle;
    }
  }
  return null;
}

String _pem(Uint8List certificate) =>
    '-----BEGIN CERTIFICATE-----\n'
    '${base64.encode(certificate)}\n'
    '-----END CERTIFICATE-----\n';

// RSA and ECDSA, with SHA-1 or SHA-2.
const _signatures = {
  '2a864886f70d010105',
  '2a864886f70d01010b',
  '2a864886f70d01010c',
  '2a864886f70d01010d',
  '2a8648ce3d0401',
  '2a8648ce3d040302',
  '2a8648ce3d040303',
  '2a8648ce3d040304',
};
const _rsaKey = '2a864886f70d010101';
const _ecKey = '2a8648ce3d0201';
// P-256, P-384 and P-521.
const _curves = {'2a8648ce3d030107', '2b81040022', '2b81040023'};

/// Whether the DER [certificate] is one that Mbed TLS reads. A single one it
/// cannot read makes FFmpeg refuse the whole file, and Windows still lists
/// some, such as roots signed with MD2.
bool usesCommonAlgorithms(Uint8List certificate) {
  final [body, signature, _] = _elements(_elements(certificate).single);
  final fields = _elements(body);
  // The version is an optional first field, with the context tag 0.
  final keyIndex = body.first == 0xa0 ? 6 : 5;
  final key = _elements(_elements(fields[keyIndex]).first);
  final algorithm = _hex(key.first);

  return _signatures.contains(_hex(_elements(signature).first)) &&
      (algorithm == _rsaKey ||
          algorithm == _ecKey && _curves.contains(_hex(key[1])));
}

/// The content of each element found in the content of a DER element.
List<Uint8List> _elements(Uint8List content) {
  final elements = <Uint8List>[];
  var at = 0;
  while (at < content.length) {
    var length = content[at + 1];
    at += 2;
    if (length >= 0x80) {
      final size = length - 0x80;
      length = 0;
      for (var i = 0; i < size; i++) {
        length = length << 8 | content[at++];
      }
    }
    elements.add(Uint8List.sublistView(content, at, at + length));
    at += length;
  }
  return elements;
}

String _hex(Uint8List bytes) =>
    bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
