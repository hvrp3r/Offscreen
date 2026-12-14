import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

// Every record points back to the name of the question.
List<int> _record(int type, List<int> data) => [
  0xc0, 12, 0, type, 0, 1, 0, 0, 0, 120, //
  data.length >> 8, data.length & 0xff, ...data,
];

Uint8List _answer(List<String> texts) {
  final question = discoveryQuery(7).sublist(12);
  return Uint8List.fromList([
    0, 7, 0x84, 0, 0, 1, 0, 0, 0, 0, 0, 3, //
    ...question,
    ..._record(33, [0, 0, 0, 0, 0x20, 0xe5, 0xc0, 12]),
    ..._record(16, [
      for (final text in texts) ...[
        utf8.encode(text).length,
        ...utf8.encode(text),
      ],
    ]),
    ..._record(1, [10, 0, 0, 2]),
  ]);
}

void main() {
  test('reads what a server answers', () {
    final server = readAnnouncement(
      _answer(['id=1', 'name=Salon télé', 'version=0.1.0', 'fp=abcd']),
      sender: '192.168.1.10',
    )!;

    expect(server.id, '1');
    expect(server.name, 'Salon télé');
    expect(server.fingerprint, 'abcd');
    expect(server.port, 8421);
    expect(server.hosts, ['192.168.1.10', '10.0.0.2']);
  });

  test('ignores what is not an announcement', () {
    final answer = _answer(['id=1', 'name=x', 'fp=a']);

    expect(readAnnouncement(discoveryQuery(1), sender: 'a'), isNull);
    expect(readAnnouncement(_answer(['name=x']), sender: 'a'), isNull);
    for (var length = 0; length < answer.length; length++) {
      expect(
        readAnnouncement(answer.sublist(0, length), sender: 'a'),
        isNull,
        reason: '$length bytes',
      );
    }
  });
}
