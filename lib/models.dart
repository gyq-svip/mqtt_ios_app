// 数据模型：Broker 配置 / 通用面板控件 / 时序点 / 日志
// 全部支持 JSON 序列化，便于本地持久化与导入导出。
import 'dart:convert';

/// MQTT Broker 连接配置
class MqttConfig {
  String host;
  int port;
  String clientId;
  String username;
  String password;
  bool autoConnect;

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

/// 面板控件类型：所有开发模块都能用这几类自由拼装
enum PanelWidgetType {
  group, // 分组标题（纯布局）
  switcher, // 开关：订阅状态主题 + 发布命令
  button, // 按钮：点一下发指定主题+内容
  value, // 数值显示：订阅主题显示最新值
  chart, // 曲线：订阅数值主题画历史折线
  log, // 日志窗口：显示全局消息流
  slider, // 滑杆：发数值命令
  indicator, // 状态指示灯
}

String widgetTypeName(PanelWidgetType t) {
  switch (t) {
    case PanelWidgetType.group:
      return '分组标题';
    case PanelWidgetType.switcher:
      return '开关';
    case PanelWidgetType.button:
      return '按钮';
    case PanelWidgetType.value:
      return '数值显示';
    case PanelWidgetType.chart:
      return '曲线图';
    case PanelWidgetType.log:
      return '日志窗口';
    case PanelWidgetType.slider:
      return '滑杆';
    case PanelWidgetType.indicator:
      return '状态指示灯';
  }
}

/// 一个可自定义控件。所有字段都能在编辑器里改，绑定到任意 MQTT 主题。
class PanelWidget {
  String id;
  PanelWidgetType type;
  String title;
  int span; // 1=半行  2=整行
  int color; // ARGB，0=用默认主题色
  int icon; // IconData.codePoint，0=用类型默认图标

  String topic; // 订阅主题
  String pubTopic; // 发布主题
  String payload; // 按钮内容 / 滑杆模板（{v} 会被数值替换）
  String payloadOn; // 开关开
  String payloadOff; // 开关关
  String jsonPath; // 从 JSON 里取值，如 a 或 data.temp；留空取原始
  String valueOn; // 判定"开"的值，默认 1（也兼容 true/on）
  String unit; // 单位
  String text; // 分组标题的副标题 / 备注
  String filter; // 日志过滤（主题前缀或关键字，留空全部）

  double min; // 曲线 Y 轴下限 / 滑杆最小
  double max; // 曲线 Y 轴上限 / 滑杆最大
  bool autoRange; // 曲线自动缩放 Y 轴
  int decimals; // 数值小数位
  int maxPoints; // 曲线保留点数
  int qos;
  bool retain;

  PanelWidget({
    required this.id,
    this.type = PanelWidgetType.button,
    this.title = '',
    this.span = 1,
    this.color = 0,
    this.icon = 0,
    this.topic = '',
    this.pubTopic = '',
    this.payload = '',
    this.payloadOn = 'on',
    this.payloadOff = 'off',
    this.jsonPath = '',
    this.valueOn = '1',
    this.unit = '',
    this.text = '',
    this.filter = '',
    this.min = 0,
    this.max = 100,
    this.autoRange = true,
    this.decimals = 1,
    this.maxPoints = 120,
    this.qos = 0,
    this.retain = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'span': span,
        'color': color,
        'icon': icon,
        'topic': topic,
        'pubTopic': pubTopic,
        'payload': payload,
        'payloadOn': payloadOn,
        'payloadOff': payloadOff,
        'jsonPath': jsonPath,
        'valueOn': valueOn,
        'unit': unit,
        'text': text,
        'filter': filter,
        'min': min,
        'max': max,
        'autoRange': autoRange,
        'decimals': decimals,
        'maxPoints': maxPoints,
        'qos': qos,
        'retain': retain,
      };

  factory PanelWidget.fromJson(Map<String, dynamic> j) => PanelWidget(
        id: j['id'] ?? 'w${DateTime.now().microsecondsSinceEpoch}',
        type: PanelWidgetType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => PanelWidgetType.button,
        ),
        title: j['title'] ?? '',
        span: j['span'] ?? 1,
        color: j['color'] ?? 0,
        icon: j['icon'] ?? 0,
        topic: j['topic'] ?? '',
        pubTopic: j['pubTopic'] ?? '',
        payload: j['payload'] ?? '',
        payloadOn: j['payloadOn'] ?? 'on',
        payloadOff: j['payloadOff'] ?? 'off',
        jsonPath: j['jsonPath'] ?? '',
        valueOn: j['valueOn'] ?? '1',
        unit: j['unit'] ?? '',
        text: j['text'] ?? '',
        filter: j['filter'] ?? '',
        min: (j['min'] as num?)?.toDouble() ?? 0,
        max: (j['max'] as num?)?.toDouble() ?? 100,
        autoRange: j['autoRange'] ?? true,
        decimals: j['decimals'] ?? 1,
        maxPoints: j['maxPoints'] ?? 120,
        qos: j['qos'] ?? 0,
        retain: j['retain'] ?? false,
      );
}

/// 曲线上的一个数据点
class DataPoint {
  final int ts; // 毫秒时间戳
  final double v;
  const DataPoint(this.ts, this.v);

  Map<String, dynamic> toJson() => {'t': ts, 'v': v};
  factory DataPoint.fromJson(Map<String, dynamic> j) =>
      DataPoint(j['t'] ?? 0, (j['v'] as num?)?.toDouble() ?? 0);
}

/// 一条通信日志（收 / 发 / 系统）
class LogEntry {
  final int ts;
  final String dir; // in / out / sys
  final String topic;
  final String payload;
  const LogEntry(this.ts, this.dir, this.topic, this.payload);
}

/// 旧版设备模型（保留兼容旧的导入导出配置）
class RelayDevice {
  String id;
  String name;
  List<bool> state;

  RelayDevice({required this.id, this.name = '', List<bool>? state})
      : state = state ?? [false, false, false, false];

  void setField(int ch, bool on) {
    if (ch >= 0 && ch < 4) state[ch] = on;
  }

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

class MonitorItem {
  String name;
  String topic;
  String unit;
  String jsonPath;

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

class CustomAction {
  String label;
  String topic;
  String payload;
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

/// 从原始 payload 里按 jsonPath 提取值（支持 a.b.c 层级）
String extractValue(String raw, String jsonPath) {
  if (jsonPath.trim().isEmpty) return raw;
  try {
    final j = jsonDecode(raw);
    dynamic cur = j;
    for (final p in jsonPath.split('.')) {
      if (cur is Map) {
        cur = cur[p];
      } else if (cur is List && int.tryParse(p) != null) {
        cur = cur[int.parse(p)];
      } else {
        return raw;
      }
    }
    return cur?.toString() ?? raw;
  } catch (_) {
    return raw;
  }
}

String extractMonitorValue(MonitorItem m, String raw) =>
    extractValue(raw, m.jsonPath);

/// 判定状态值是不是"开"
bool isOnValue(String raw, String onValue) {
  final s = raw.trim().toLowerCase();
  final on = onValue.trim().toLowerCase();
  if (s == on) return true;
  const trues = ['1', 'true', 'on', 'yes', 'open', 'high'];
  const falses = ['0', 'false', 'off', 'no', 'close', 'closed', 'low'];
  if (on != '1' && trues.contains(on)) return trues.contains(s);
  if (falses.contains(s)) return false;
  return trues.contains(s);
}

double? parseDouble(String raw, String jsonPath) {
  final s = extractValue(raw, jsonPath).trim();
  return double.tryParse(s) ??
      double.tryParse(RegExp(r'-?\d+(\.\d+)?').firstMatch(s)?.group(0) ?? '');
}
