/// Why a pairing failed.
enum PairingFailure { wrongCode, noCode, unreachable, unknown }

class PairingException implements Exception {
  const PairingException(this.failure);

  final PairingFailure failure;

  @override
  String toString() => 'PairingException: ${failure.name}';
}

/// What the QR code of a server contains.
class PairingLink {
  const PairingLink({
    required this.name,
    required this.hosts,
    required this.port,
    required this.fingerprint,
    required this.code,
  });

  final String name;

  /// The addresses the server may be reached at.
  final List<String> hosts;

  final int port;
  final String fingerprint;
  final String code;

  /// Reads an `offscreen://pair` link, or returns null.
  static PairingLink? tryParse(String text) {
    final uri = Uri.tryParse(text);
    if (uri == null || uri.scheme != 'offscreen' || uri.host != 'pair') {
      return null;
    }
    final parameters = uri.queryParametersAll;
    final hosts = parameters['host'] ?? const [];
    final port = int.tryParse(uri.queryParameters['port'] ?? '');
    final fingerprint = uri.queryParameters['fp'] ?? '';
    final code = uri.queryParameters['code'] ?? '';
    if (hosts.isEmpty ||
        hosts.any((host) => !RegExp(r'^[0-9A-Za-z.\-:]+$').hasMatch(host)) ||
        port == null ||
        port < 1 ||
        port > 65535 ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(fingerprint) ||
        !RegExp(r'^[0-9]{6}$').hasMatch(code)) {
      return null;
    }
    return PairingLink(
      name: uri.queryParameters['name'] ?? hosts.first,
      hosts: hosts,
      port: port,
      fingerprint: fingerprint,
      code: code,
    );
  }
}

/// What a server shows to let a device pair.
class PairingStatus {
  const PairingStatus({
    required this.shared,
    required this.port,
    required this.addresses,
    this.securityCode,
    this.code,
  });

  factory PairingStatus.fromJson(Map<String, dynamic> json) => PairingStatus(
    shared: json['shared'] as bool,
    port: json['port'] as int,
    addresses: (json['addresses'] as List<dynamic>).cast<String>(),
    securityCode: json['securityCode'] as String?,
    code: switch (json['code']) {
      final Map<String, dynamic> code => PairingCode.fromJson(code),
      _ => null,
    },
  );

  /// Whether the server listens on the network, so that devices can pair.
  final bool shared;

  final int port;
  final List<String> addresses;
  final String? securityCode;
  final PairingCode? code;
}

class PairingCode {
  const PairingCode({
    required this.value,
    required this.expiresIn,
    required this.qr,
  });

  factory PairingCode.fromJson(Map<String, dynamic> json) => PairingCode(
    value: json['code'] as String,
    expiresIn: Duration(seconds: json['expiresInSeconds'] as int),
    qr: (json['qr'] as List<dynamic>).cast<String>(),
  );

  final String value;
  final Duration expiresIn;

  /// The modules of the QR code, one string of 0 and 1 per row.
  final List<String> qr;
}

class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.pairedAt,
    this.lastSeenAt,
  });

  factory PairedDevice.fromJson(Map<String, dynamic> json) => PairedDevice(
    id: json['id'] as String,
    name: json['name'] as String,
    platform: json['platform'] as String,
    pairedAt: DateTime.parse(json['pairedAt'] as String),
    lastSeenAt: switch (json['lastSeenAt']) {
      final String date => DateTime.parse(date),
      _ => null,
    },
  );

  final String id;
  final String name;
  final String platform;
  final DateTime pairedAt;
  final DateTime? lastSeenAt;
}
