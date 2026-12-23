import 'dart:async';
import 'dart:io';
import 'package:simple_live_core/src/common/web_socket_util.dart';
import 'package:test/test.dart';

void main() {
  test(
    'close while handshake pending never emits ready or starts heartbeat',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final incoming = Completer<HttpRequest>();
      final accept = Completer<void>();
      server.listen((request) async {
        incoming.complete(request);
        await accept.future;
        try {
          final socket = await WebSocketTransformer.upgrade(request);
          await socket.close();
        } catch (_) {}
      });
      int ready = 0, heartbeats = 0;
      final client = WebScoketUtils(
        url: 'ws://127.0.0.1:${server.port}',
        heartBeatTime: 10,
        reconnectDelay: const Duration(milliseconds: 20),
        onReady: () => ready++,
        onHeartBeat: () => heartbeats++,
      );
      try {
        client.connect();
        await incoming.future.timeout(const Duration(seconds: 2));
        client.close();
        accept.complete();
        await Future<void>.delayed(const Duration(milliseconds: 150));
        expect(ready, 0);
        expect(heartbeats, 0);
        expect(client.status, SocketStatus.closed);
        expect(client.reconnectTimer, isNull);
      } finally {
        client.close();
        await server.close(force: true);
      }
    },
  );

  test(
    'socket close automatically rejoins; explicit close stops retries',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      int connected = 0;
      final sockets = <WebSocket>[];
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket);
        connected++;
        if (connected == 1) {
          await socket.close();
        } else {
          socket.add('new message');
        }
      });
      final received = Completer<dynamic>();
      final client = WebScoketUtils(
        url: 'ws://127.0.0.1:${server.port}',
        heartBeatTime: 1000,
        reconnectDelay: const Duration(milliseconds: 20),
        onMessage: (data) {
          if (!received.isCompleted) received.complete(data);
        },
      );
      try {
        client.connect();
        expect(
          await received.future.timeout(const Duration(seconds: 3)),
          'new message',
        );
        expect(connected, 2);
        client.close();
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(connected, 2);
      } finally {
        client.close();
        for (final s in sockets) {
          await s.close();
        }
        await server.close(force: true);
      }
    },
  );
  test(
    'failed handshake retries and can recover from a temporary HTTP error',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      int attempts = 0;
      WebSocket? socket;
      server.listen((request) async {
        if (++attempts == 1) {
          request.response.statusCode = 503;
          await request.response.close();
        } else {
          socket = await WebSocketTransformer.upgrade(request);
          socket!.add('recovered');
        }
      });
      final received = Completer<dynamic>();
      final client = WebScoketUtils(
        url: 'ws://127.0.0.1:${server.port}',
        heartBeatTime: 1000,
        reconnectDelay: const Duration(milliseconds: 20),
        onMessage: (data) {
          if (!received.isCompleted) received.complete(data);
        },
      );
      try {
        client.connect();
        expect(
          await received.future.timeout(const Duration(seconds: 3)),
          'recovered',
        );
        expect(attempts, 2);
      } finally {
        client.close();
        await socket?.close();
        await server.close(force: true);
      }
    },
  );
}
