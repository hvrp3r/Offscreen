import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_connection/offscreen_connection.dart';

/// Servers that answer the health check, by host.
class FakeNetwork {
  /// Whether each reachable host sees the client as local.
  final hosts = <String, bool>{};

  OffscreenApiClient client(String baseUrl) => OffscreenApiClient(
    baseUrl: baseUrl,
    httpClient: MockClient((request) async {
      final local = hosts[request.url.host];
      if (local == null) throw http.ClientException('refused');
      return http.Response(
        '{"status":"ok","version":"0.1.0","local":$local}',
        200,
      );
    }),
  );
}

class FakeCoreProcess implements CoreProcess {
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
    exit();
  }
}

class MemoryStore implements CoreChoiceStore {
  MemoryStore([this.choice]);

  CoreChoice? choice;

  @override
  Future<CoreChoice?> read() async => choice;

  @override
  Future<void> write(CoreChoice value) async => choice = value;
}
