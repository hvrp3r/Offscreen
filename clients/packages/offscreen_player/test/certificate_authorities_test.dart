import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_player/src/certificate_authorities.dart';

const _ecdsaCertificate = '../offscreen_api/test/certificate.pem';
const _rsaCertificate = '../../apps/tv/integration_test/localhost.pem';

const _sha256WithRsa = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x0b];
const _p256 = [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07];

Uint8List _read(String path) => base64.decode(
  LineSplitter.split(File(path).readAsStringSync())
      .where((line) => !line.startsWith('-----'))
      .join(),
);

/// Changes the last byte of the last occurrence of [identifier].
Uint8List _replace(Uint8List certificate, List<int> identifier, int byte) {
  for (var at = certificate.length - identifier.length; at >= 0; at--) {
    final found = certificate.sublist(at, at + identifier.length);
    if (found.join(',') == identifier.join(',')) {
      return Uint8List.fromList(certificate)
        ..[at + identifier.length - 1] = byte;
    }
  }
  throw StateError('Not in the certificate');
}

void main() {
  test('keeps an ECDSA certificate on a NIST curve', () {
    expect(usesCommonAlgorithms(_read(_ecdsaCertificate)), isTrue);
  });

  test('keeps an RSA certificate signed with SHA-256', () {
    expect(usesCommonAlgorithms(_read(_rsaCertificate)), isTrue);
  });

  test('leaves out a certificate signed with MD2', () {
    final md2 = _replace(_read(_rsaCertificate), _sha256WithRsa, 0x02);

    expect(usesCommonAlgorithms(md2), isFalse);
  });

  test('leaves out a certificate on another curve', () {
    final unknown = _replace(_read(_ecdsaCertificate), _p256, 0x7f);

    expect(usesCommonAlgorithms(unknown), isFalse);
  });

  test('writes the authorities of Windows for libmpv', () async {
    final directory = await Directory.systemTemp.createTemp('offscreen-');
    addTearDown(() => directory.delete(recursive: true));

    final authorities = await systemAuthorities(directory);

    expect(
      await authorities!.readAsString(),
      startsWith('-----BEGIN CERTIFICATE-----'),
    );
  }, skip: Platform.isWindows ? false : 'Only Windows needs this file');
}
