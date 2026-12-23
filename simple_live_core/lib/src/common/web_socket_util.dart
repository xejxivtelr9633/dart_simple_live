import 'dart:async';

import 'package:web_socket_channel/io.dart';

enum SocketStatus { connected, failed, closed }

class WebScoketUtils {
  SocketStatus status = SocketStatus.closed;

  /// 链接
  final String url;

  /// 备用链接
  final String? backupUrl;

  /// 心跳时间
  final int heartBeatTime;
  final Duration reconnectDelay;

  /// 接收到信息
  final Function(dynamic)? onMessage;

  /// 连接关闭
  final Function(String msg)? onClose;

  /// 尝试重连
  final Function()? onReconnect;

  /// 准备就绪
  final Function()? onReady;

  /// 心跳
  final Function()? onHeartBeat;

  /// 请求头
  Map<String, dynamic>? headers;
  WebScoketUtils({
    required this.url,
    required this.heartBeatTime,
    this.reconnectDelay = const Duration(seconds: 5),
    this.onMessage,
    this.onClose,
    this.onReconnect,
    this.onReady,
    this.onHeartBeat,
    this.headers,
    this.backupUrl,
  });
  IOWebSocketChannel? webSocket;
  Timer? heartBeatTimer;

  /// 重连次数
  int reconnectTime = 0;
  Timer? reconnectTimer;

  /// 最大重连次数
  int maxReconnectTime = 5;

  StreamSubscription<dynamic>? streamSubscription;

  int _generation = 0;
  bool _stopped = true;
  bool _usingBackup = false;

  void connect({bool retry = false}) async {
    // A close or newer connect may occur while channel.ready is pending.
    _stopped = false;
    final generation = ++_generation;
    _disposeConnection();
    bool current() => !_stopped && generation == _generation;
    try {
      _usingBackup = backupUrl != null && backupUrl!.isNotEmpty && retry;
      final wsurl = _usingBackup ? backupUrl! : url;
      final channel = IOWebSocketChannel.connect(
        wsurl,
        connectTimeout: const Duration(seconds: 10),
        headers: headers,
      );
      webSocket = channel;
      // Listen before awaiting ready so a handshake failure cannot emit an
      // uncaught asynchronous stream error.
      streamSubscription = channel.stream.listen(
        (data) {
          if (current()) receiveMessage(data);
        },
        onError: (Object error, StackTrace stack) {
          if (current()) _connectionFailed(error);
        },
        onDone: () {
          if (current()) _scheduleReconnect();
        },
      );
      await channel.ready;
      if (!current()) return;
      status = SocketStatus.connected;
      onReady?.call();
      heartBeatTimer = Timer.periodic(Duration(milliseconds: heartBeatTime), (
        _,
      ) {
        if (current()) onHeartBeat?.call();
      });
    } catch (e) {
      if (!current()) return;
      if (!retry && backupUrl != null && backupUrl!.isNotEmpty) {
        connect(retry: true);
      } else {
        _connectionFailed(e);
      }
    }
  }

  void receiveMessage(dynamic data) {
    reconnectTime = 0;
    onMessage?.call(data);
  }

  void _connectionFailed(Object error) {
    if (_stopped) return;
    status = SocketStatus.failed;
    onClose?.call(error.toString());
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_stopped || reconnectTimer != null) return;
    // Invalidate handlers before cancelling to suppress an onDone from the
    // same failed socket and any late ready callback.
    final generation = ++_generation;
    _disposeConnection();
    if (reconnectTime >= maxReconnectTime) {
      _stopped = true;
      onClose?.call("重连超过最大次数，与服务器断开连接");
      return;
    }
    reconnectTime++;
    onReconnect?.call();
    reconnectTimer = Timer(reconnectDelay, () {
      if (!_stopped && generation == _generation) {
        connect(
          retry: !_usingBackup && backupUrl != null && backupUrl!.isNotEmpty,
        );
      }
    });
  }

  void sendMessage(dynamic message) {
    if (status == SocketStatus.connected) {
      webSocket?.sink.add(message);
    }
  }

  void close() {
    _stopped = true;
    _generation++;
    _disposeConnection();
  }

  void _disposeConnection() {
    status = SocketStatus.closed;
    heartBeatTimer?.cancel();
    heartBeatTimer = null;
    reconnectTimer?.cancel();
    reconnectTimer = null;
    final subscription = streamSubscription;
    streamSubscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel().catchError((Object _) {}));
    }
    final channel = webSocket;
    webSocket = null;
    if (channel != null) {
      unawaited(
        channel.sink.close().then<void>((_) {}, onError: (Object _) {}),
      );
    }
  }
}
