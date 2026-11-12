// MQTT 通信层：封装 mqtt_client，固定使用 MQTT 3.1.1（对接 ESP32/PicoMQTT 网关）。
// 支持：连接/断开、订阅、发布、断线回调、消息回调。
import 'dart:async';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'models.dart';

class MqttService {
  MqttServerClient? _client;

  /// 最近一次连接失败的原始错误（给上层显示/翻译成人话）
  String lastError = '';

  /// 收到消息回调：topic + payload
  void Function(String topic, String payload)? onMessage;

  /// 连接状态变化回调
  void Function(bool connected)? onStatus;

  bool get isConnected =>
      _client?.connectionStatus?.state == MqttConnectionState.connected;

  bool get _hasUpdates => _client?.updates != null;

  Future<bool> connect(
    MqttConfig cfg, {
    Duration timeout = const Duration(seconds: 10),
    bool useWill = true,
  }) async {
    lastError = '';
    final id = cfg.clientId.isEmpty
        ? 'mqtt_ios_app_${DateTime.now().millisecondsSinceEpoch}'
        : cfg.clientId;

    // TCP 与 WebSocket 的构造方式不同：WebSocket 必须把 ws://host:port/path
    // 整体作为 server 传进去（mqtt_client 内部会 Uri.parse 后补端口）。
    if (cfg.isWebSocket) {
      _client = MqttServerClient.withPort(cfg.wsUri, id, cfg.port)
        ..useWebSocket = true;
    } else {
      _client = MqttServerClient(cfg.host, id)..port = cfg.port;
    }

    _client!
      ..keepAlivePeriod = 30
      ..logging(on: false)
      ..onDisconnected = () {
        onStatus?.call(false);
      }
      ..onConnected = () {
        onStatus?.call(true);
      }
      ..onSubscribed = (_) {}
      ..setProtocolV311(); // ★ 必须 3.1.1，PicoMQTT 不支持 5.0

    var conn = MqttConnectMessage()
        .withClientIdentifier(_client!.clientIdentifier)
        .startClean();
    if (useWill) {
      conn = conn
          .withWillTopic('broker/status')
          .withWillMessage('offline')
          .withWillQos(MqttQos.atMostOnce);
    }
    if (cfg.username.isNotEmpty) {
      conn.authenticateAs(cfg.username, cfg.password);
    }
    _client!.connectionMessage = conn;

    try {
      // iOS 首次弹「本地网络」授权时，socket 可能一直挂起；给个上限，
      // 超时后由上层自动重试（用户点「允许」后下一次就能连上）。
      await _client!.connect().timeout(
        timeout,
        onTimeout: () => null,
      );
    } catch (e) {
      lastError = e.toString();
      _client!.disconnect();
      return false;
    }

    final st = _client!.connectionStatus;
    if (st?.state != MqttConnectionState.connected) {
      lastError = lastError.isEmpty
          ? 'MQTT 状态 ${st?.state ?? '未知'} / 返回码 ${st?.returnCode ?? '未知'}'
          : lastError;
      _client!.disconnect();
      return false;
    }

    if (_hasUpdates) {
      _client!.updates!.listen((List<MqttReceivedMessage<MqttMessage>> c) {
        final rec = c[0].payload as MqttPublishMessage;
        final topic = c[0].topic;
        final payload =
            MqttPublishPayload.bytesToStringAsString(rec.payload.message);
        onMessage?.call(topic, payload);
      });
    }
    return true;
  }

  void disconnect() {
    _client?.disconnect();
  }

  void subscribe(String topic) {
    if (isConnected) {
      _client!.subscribe(topic, MqttQos.atMostOnce);
    }
  }

  void publish(String topic, String payload,
      {bool retain = false, int qos = 0}) {
    if (!isConnected) return;
    final b = MqttClientPayloadBuilder();
    b.addString(payload);
    _client!.publishMessage(topic, _qos(qos), b.payload!, retain: retain);
  }

  MqttQos _qos(int q) =>
      q == 2 ? MqttQos.exactlyOnce : q == 1 ? MqttQos.atLeastOnce : MqttQos.atMostOnce;
}
