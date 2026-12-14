import 'dart:convert';

import 'package:offscreen_api/offscreen_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the core used by a client runs.
class CoreChoice {
  const CoreChoice.thisComputer() : address = null, fingerprint = null;

  const CoreChoice.network(Uri this.address, {this.fingerprint});

  /// Null for the core of this computer.
  final Uri? address;

  /// The certificate the server at [address] had when this client connected.
  final String? fingerprint;

  bool get isThisComputer => address == null;

  @override
  bool operator ==(Object other) =>
      other is CoreChoice &&
      other.address == address &&
      other.fingerprint == fingerprint;

  @override
  int get hashCode => Object.hash(address, fingerprint);

  @override
  String toString() => address?.toString() ?? 'this computer';
}

/// What a client keeps after pairing with a server.
class Pairing {
  const Pairing({required this.certificate, required this.token});

  final ServerCertificate certificate;
  final String token;
}

/// What a client remembers between two runs.
abstract interface class CoreChoiceStore {
  Future<CoreChoice?> read();

  Future<void> write(CoreChoice choice);

  /// Whether the core of this computer lets other devices connect.
  Future<bool> readSharing();

  Future<void> writeSharing(bool shared);

  Future<Pairing?> readPairing(String fingerprint);

  Future<void> writePairing(Pairing pairing);
}

class PreferencesCoreChoiceStore implements CoreChoiceStore {
  static const _key = 'core';
  static const _fingerprintKey = 'core.fingerprint';
  static const _sharingKey = 'core.shared';
  static const _pairingPrefix = 'pairing.';
  static const _thisComputer = 'local';

  final _preferences = SharedPreferencesAsync();

  @override
  Future<CoreChoice?> read() async {
    final value = await _preferences.getString(_key);
    if (value == null) return null;
    if (value == _thisComputer) return const CoreChoice.thisComputer();
    final address = Uri.tryParse(value);
    return address == null || address.host.isEmpty
        ? null
        : CoreChoice.network(
            address,
            fingerprint: await _preferences.getString(_fingerprintKey),
          );
  }

  @override
  Future<void> write(CoreChoice choice) async {
    await _preferences.setString(
      _key,
      choice.address?.toString() ?? _thisComputer,
    );
    final fingerprint = choice.fingerprint;
    if (fingerprint == null) {
      await _preferences.remove(_fingerprintKey);
    } else {
      await _preferences.setString(_fingerprintKey, fingerprint);
    }
  }

  @override
  Future<bool> readSharing() async =>
      await _preferences.getBool(_sharingKey) ?? false;

  @override
  Future<void> writeSharing(bool shared) =>
      _preferences.setBool(_sharingKey, shared);

  @override
  Future<Pairing?> readPairing(String fingerprint) async {
    final value = await _preferences.getString('$_pairingPrefix$fingerprint');
    if (value == null) return null;
    try {
      final json = jsonDecode(value) as Map<String, dynamic>;
      return Pairing(
        certificate: ServerCertificate(
          fingerprint: fingerprint,
          pem: json['certificate'] as String,
        ),
        token: json['token'] as String,
      );
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> writePairing(Pairing pairing) => _preferences.setString(
    '$_pairingPrefix${pairing.certificate.fingerprint}',
    jsonEncode({
      'certificate': pairing.certificate.pem,
      'token': pairing.token,
    }),
  );
}
