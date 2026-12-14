/// The plain HTTP port of a core, which it opens to its own machine only.
const _localPort = 8420;

/// The HTTPS port of a core shared on the network.
const _securePort = 8421;

const _loopback = {'localhost', '127.0.0.1', '::1'};

/// Reads a server address as typed by the user, such as `192.168.1.10` or
/// `nas.local:9000`. Returns null if it is not one.
Uri? parseServerAddress(String input) {
  final typed = input.trim();
  if (typed.isEmpty || typed.contains(RegExp(r'\s'))) return null;

  final hasScheme = typed.contains('://');
  var uri = Uri.tryParse(hasScheme ? typed : 'https://$typed');
  if (uri != null && !hasScheme && _loopback.contains(uri.host)) {
    uri = Uri.tryParse('http://$typed');
  }
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.host.contains('%') ||
      uri.userInfo.isNotEmpty ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }

  // Uri hides a default port, so look for one in what was typed.
  final explicitPort = RegExp(r':\d+/?$').hasMatch(typed);
  final address = uri.replace(path: '');
  if (explicitPort) return address;
  return address.replace(
    port: uri.scheme == 'https' ? _securePort : _localPort,
  );
}
