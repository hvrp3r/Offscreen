const _defaultPort = 8420;

/// Reads a server address as typed by the user, such as `192.168.1.10` or
/// `nas.local:9000`. Returns null if it is not one.
Uri? parseServerAddress(String input) {
  final typed = input.trim();
  if (typed.isEmpty || typed.contains(RegExp(r'\s'))) return null;

  final uri = Uri.tryParse(typed.contains('://') ? typed : 'http://$typed');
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
  if (explicitPort || uri.scheme == 'https') return address;
  return address.replace(port: _defaultPort);
}
