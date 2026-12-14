import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

/// A server that announces itself on the local network. Anyone there can
/// announce anything: pairing decides what to trust.
class DiscoveredServer {
  const DiscoveredServer({
    required this.id,
    required this.name,
    required this.fingerprint,
    required this.hosts,
    required this.port,
  });

  final String id;
  final String name;
  final String fingerprint;

  /// The address it answered from, then the others it announced.
  final List<String> hosts;

  final int port;
}

typedef ServerDiscovery = Future<List<DiscoveredServer>> Function();

final _group = InternetAddress('224.0.0.251');
const _port = 5353;

/// Asks every network for the servers on it, and returns those that answer
/// within [timeout].
///
/// The query comes from a port of its own, so servers answer it directly (RFC
/// 6762, section 6.7): no multicast group to join, and on Android no multicast
/// lock to hold.
Future<List<DiscoveredServer>> discoverServers({
  Duration timeout = const Duration(seconds: 2),
}) async {
  final found = <String, DiscoveredServer>{};
  final sockets = <RawDatagramSocket>[];
  // Servers ignore a query they have just seen, from whoever it came.
  final id = Random().nextInt(0xffff);
  try {
    for (final interface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    )) {
      for (final address in interface.addresses) {
        try {
          final socket = await RawDatagramSocket.bind(address, 0);
          sockets.add(socket);
          socket.setRawOption(
            RawSocketOption(
              RawSocketOption.levelIPv4,
              RawSocketOption.IPv4MulticastInterface,
              address.rawAddress,
            ),
          );
          socket.listen((event) {
            final datagram = event == RawSocketEvent.read
                ? socket.receive()
                : null;
            if (datagram == null) return;
            final server = readAnnouncement(
              datagram.data,
              sender: datagram.address.address,
            );
            if (server != null) found.putIfAbsent(server.id, () => server);
          }, onError: (Object _) {});
        } on SocketException {
          // This address cannot be used to ask.
        } on OSError {
          // The same.
        }
      }
    }
    // Sent twice, as datagrams get lost.
    for (final attempt in [id, id + 1]) {
      for (final socket in sockets) {
        try {
          socket.send(discoveryQuery(attempt), _group, _port);
        } on SocketException {
          // No route to the group from there.
        }
      }
      await Future<void>.delayed(timeout ~/ 2);
    }
  } on SocketException {
    // No network to ask.
  } finally {
    for (final socket in sockets) {
      socket.close();
    }
  }
  return found.values.toList()..sort((a, b) => a.name.compareTo(b.name));
}

/// A DNS query for the PTR records of the service.
Uint8List discoveryQuery(int id) => Uint8List.fromList([
  id >> 8, id & 0xff, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, //
  for (final label in ['_offscreen', '_tcp', 'local']) ...[
    label.length,
    ...ascii.encode(label),
  ],
  0, 0, 12, 0, 1,
]);

/// Reads the answer of a server, or returns null for anything else.
DiscoveredServer? readAnnouncement(Uint8List data, {required String sender}) {
  if (data.length < 12 || data[2] & 0x80 == 0) return null;
  int word(int at) => data[at] << 8 | data[at + 1];

  var at = 12;
  // Names are only skipped, so compression pointers are never followed.
  bool skipName() {
    while (at < data.length) {
      final length = data[at];
      if (length == 0) {
        at += 1;
        return true;
      }
      if (length >= 0xc0) {
        at += 2;
        return true;
      }
      at += 1 + length;
    }
    return false;
  }

  for (var question = 0; question < word(4); question++) {
    if (!skipName()) return null;
    at += 4;
  }

  int? port;
  final values = <String, String>{};
  final addresses = <String>{sender};
  for (var record = word(6) + word(8) + word(10); record > 0; record--) {
    if (!skipName() || at + 10 > data.length) return null;
    final type = word(at);
    final length = word(at + 8);
    at += 10;
    final end = at + length;
    if (end > data.length) return null;

    if (type == 1 && length == 4) {
      addresses.add(data.sublist(at, end).join('.'));
    } else if (type == 33 && length > 6) {
      port = word(at + 4);
    } else if (type == 16) {
      var text = at;
      while (text < end) {
        final next = text + 1 + data[text];
        if (next > end) return null;
        final line = utf8.decode(
          data.sublist(text + 1, next),
          allowMalformed: true,
        );
        final equals = line.indexOf('=');
        if (equals > 0) {
          values[line.substring(0, equals)] = line.substring(equals + 1);
        }
        text = next;
      }
    }
    at = end;
  }

  final id = values['id'];
  final name = values['name'];
  final fingerprint = values['fp'];
  return id == null || name == null || fingerprint == null || port == null
      ? null
      : DiscoveredServer(
          id: id,
          name: name,
          fingerprint: fingerprint,
          hosts: addresses.toList(),
          port: port,
        );
}
