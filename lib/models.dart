/// 数据模型：Broker 配置 / 继电设备 / 传感器监控 / 自定义按钮
/// 全部支持 JSON 序列化，便于本地持久化与导入导出。
import 'dart:convert';

/// MQTT Broker 连接配置
class MqttConfig {
  String host; // IP 或域名，例如 192.168.71.89 / mqtt.local
  int port; // 1883
  String clientId; // 留空则自动生成
  String username; // NAS 带认证 broker 用，局域网可空
  String password;
  bool autoConnect; // 启动自动连接

  MqttConfig({
    this.host = '192.168.71.89',
    this.port = 1883,
    this.clientId = '',
    this.username = '',
    this.password = '',
    this.autoConnect = true,
  });

  Map<String, dynamic> toJson() => {
        'host': host,
        'port': port,
        'clientId': clientId,
        'username': username,
        'password': password,
        'autoConnect': autoConnect,
      };

  factory MqttConfig.fromJson(Map<String, dynamic> j) => MqttConfig(
        host: j['host'] ?? '192.168.71.89',
        port: j['port'] ?? 1883,
        clientId: j['clientId'] ?? '',
        username: j['username'] ?? '',
        password: j['password'] ?? '',
        autoConnect: j['autoConnect'] ?? true,
      );
}

/// 继电设备：对应网关上一个 ESP-NOW 节点（如 relay1）
/// 状态主题 nodes/<id>/state，命令主题 cmd/<id>
class RelayDevice {
  String id; // 节点 ID，例如 relay1
  String name; // 显示名称
  List<bool> state; // [A,B,C,D] 四路开关状态

  RelayDevice({required this.id, this.name = '', List<bool>? state})
      : state = state ?? [false, false, false, false];

  /// 乐观更新单路（等网关回显状态前先本地翻转，体验更跟手）
  void setField(int ch, bool on) {
    if (ch >= 0 && ch < 4) state[ch] = on;
  }

  /// 从网关回显的 JSON 更新状态：{"a":1,"b":0,"c":1,"d":0}
  void setState(Map<String, dynamic> j) {
    if (j.containsKey('a')) state[0] = j['a'] == 1 || j['a'] == true;
    if (j.containsKey('b')) state[1] = j['b'] == 1 || j['b'] == true;
    if (j.containsKey('c')) state[2] = j['c'] == 1 || j['c'] == true;
    if (j.containsKey('d')) state[3] = j['d'] == 1 || j['d'] == true;
  }

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'state': state};

  factory RelayDevice.fromJson(Map<String, dynamic> j) => RelayDevice(
        id: j['id'],
        name: j['name'] ?? '',
        state: List<bool>.from((j['state'] as List? ?? [false, false, false, false])
            .map((e) => e == 1 || e == true)),
      );
}

/// 传感器监控卡片：订阅一个主题并显示最新值（支持从 JSON 提取值）
class MonitorItem {
  String name; // 显示名称
  String topic; // MQTT 主题，例如 sensors/dht22/temperature
  String unit; // 单位，例如 °C / %
  String jsonPath; // 若主题为 JSON，填取值路径（如 temp；留空显示原始）

  MonitorItem({this.name = '', this.topic = '', this.unit = '', this.jsonPath = ''});

  Map<String, dynamic> toJson() =>
      {'name': name, 'topic': topic, 'unit': unit, 'jsonPath': jsonPath};

  factory MonitorItem.fromJson(Map<String, dynamic> j) => MonitorItem(
        name: j['name'] ?? '',
        topic: j['topic'] ?? '',
        unit: j['unit'] ?? '',
        jsonPath: j['jsonPath'] ?? '',
      );
}

/// 自定义按钮：点一下把指定主题+内容发出去（你最想要的“发送指定参数”）
class CustomAction {
  String label; // 按钮文字
  String topic; // 目标主题，例如 cmd/relay1
  String payload; // 发送内容，例如 JDQaon
  int qos;
  bool retain;

  CustomAction(
      {this.label = '',
      this.topic = '',
      this.payload = '',
      this.qos = 0,
      this.retain = false});

  Map<String, dynamic> toJson() => {
        'label': label,
        'topic': topic,
        'payload': payload,
        'qos': qos,
        'retain': retain,
      };

  factory CustomAction.fromJson(Map<String, dynamic> j) => CustomAction(
        label: j['label'] ?? '',
        topic: j['topic'] ?? '',
        payload: j['payload'] ?? '',
        qos: j['qos'] ?? 0,
        retain: j['retain'] ?? false,
      );
}

/// 从 MonitorItem 的原始 payload 中提取要显示的值
String extractMonitorValue(MonitorItem m, String raw) {
  if (m.jsonPath.isEmpty) return raw;
  try {
    final j = jsonDecode(raw);
    dynamic cur = j;
    for (final p in m.jsonPath.split('.')) {
      if (cur is Map) {
        cur = cur[p];
      } else {
        return raw;
      }
    }
    return cur?.toString() ?? raw;
  } catch (_) {
    return raw;
  }
}
