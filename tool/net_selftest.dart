// 一次性自测脚本（不进 App，不参与构建）：
// ignore_for_file: avoid_print
// 验证 TCP / WS / WSS 三种传输方式的 URI 拼法在 mqtt_client 10.5.1 下确实能连上。
// 用法：dart run tool/net_selftest.dart
import 'package:mqtt_controller/models.dart';
import 'package:mqtt_controller/mqtt_service.dart';

Future<void> tryCfg(String label, MqttConfig c) async {
  final s = MqttService();
  final sw = Stopwatch()..start();
  final ok = await s.connect(c,
      timeout: const Duration(seconds: 8), useWill: false);
  sw.stop();
  print('$label -> ${ok ? "OK" : "FAIL"} ${sw.elapsedMilliseconds}ms'
      '${ok ? "" : "  err=${s.lastError}"}');
  s.disconnect();
  await Future.delayed(const Duration(milliseconds: 400));
}

Future<void> main() async {
  final stamp = DateTime.now().millisecondsSinceEpoch % 99999;
  print('=== broker.emqx.io ===');
  await tryCfg(
      'TCP  1883',
      MqttConfig(
          host: 'broker.emqx.io', port: 1883, clientId: 'selftest_tcp_$stamp'));
  await tryCfg(
      'WS   8083',
      MqttConfig(
          host: 'broker.emqx.io',
          port: 8083,
          transport: MqttTransport.ws,
          wsPath: '/mqtt',
          clientId: 'selftest_ws_$stamp'));
  await tryCfg(
      'WSS  8084',
      MqttConfig(
          host: 'broker.emqx.io',
          port: 8084,
          transport: MqttTransport.wss,
          wsPath: '/mqtt',
          clientId: 'selftest_wss_$stamp'));
  print('endpoint 示例：${MqttConfig(transport: MqttTransport.wss, host: 'x.io', port: 8084, wsPath: 'mqtt').endpoint}');
}
