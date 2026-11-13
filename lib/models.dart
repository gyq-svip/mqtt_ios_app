// 数据模型：Broker 配置 / 多页面面板 / 通用控件 / 曲线序列 / 状态规则 / 时序点 / 日志
import 'dart:convert';

/// 传输方式：
/// - tcp：普通 MQTT（1883），局域网最省事，但 iOS 访问私有地址要「本地网络」授权
/// - ws ：MQTT over WebSocket（8083），走公网 broker / 域名时能完全绕开本地网络授权
/// - wss：WebSocket + TLS（8084），公网/域名场景推荐
enum MqttTransport { tcp, ws, wss }

String mqttTransportLabel(MqttTransport t) {
  switch (t) {
    case MqttTransport.tcp:
      return 'TCP';
    case MqttTransport.ws:
      return 'WebSocket';
    case MqttTransport.wss:
      return 'WSS';
  }
}

/// 各传输方式的默认端口
int defaultPortFor(MqttTransport t) {
  switch (t) {
    case MqttTransport.tcp:
      return 1883;
    case MqttTransport.ws:
      return 8083;
    case MqttTransport.wss:
      return 8084;
  }
}

/// MQTT Broker 连接配置
class MqttConfig {
  String host;
  int port;
  String clientId;
  String username;
  String password;
  bool autoConnect;

  /// 传输方式（tcp / ws / wss）
  MqttTransport transport;

  /// WebSocket 路径（EMQX 默认 /mqtt，mosquitto 常见 /mqtt 或 /ws）
  String wsPath;

  MqttConfig({
    this.host = '192.168.71.89',
    this.port = 1883,
    this.clientId = '',
    this.username = '',
    this.password = '',
    this.autoConnect = true,
    this.transport = MqttTransport.tcp,
    this.wsPath = '/mqtt',
  });

  bool get isWebSocket => transport != MqttTransport.tcp;

  /// 给用户看的连接目标，例如 192.168.71.89:1883 或 ws://xxx:8083/mqtt
  String get endpoint {
    switch (transport) {
      case MqttTransport.tcp:
        return '$host:$port';
      case MqttTransport.ws:
        return 'ws://$host:$port${_normPath(wsPath)}';
      case MqttTransport.wss:
        return 'wss://$host:$port${_normPath(wsPath)}';
    }
  }

  /// mqtt_client 的 WebSocket 实现要求 server 参数是带 scheme 的 URI
  String get wsUri {
    final scheme = transport == MqttTransport.wss ? 'wss' : 'ws';
    return '$scheme://$host:$port${_normPath(wsPath)}';
  }

  static String _normPath(String p) {
    final t = p.trim();
    if (t.isEmpty) return '/';
    return t.startsWith('/') ? t : '/$t';
  }

  Map<String, dynamic> toJson() => {
        'host': host,
        'port': port,
        'clientId': clientId,
        'username': username,
        'password': password,
        'autoConnect': autoConnect,
        'transport': transport.name,
        'wsPath': wsPath,
      };

  factory MqttConfig.fromJson(Map<String, dynamic> j) => MqttConfig(
        host: j['host'] ?? '192.168.71.89',
        port: j['port'] ?? 1883,
        clientId: j['clientId'] ?? '',
        username: j['username'] ?? '',
        password: j['password'] ?? '',
        autoConnect: j['autoConnect'] ?? true,
        transport: MqttTransport.values.firstWhere(
          (e) => e.name == (j['transport'] ?? 'tcp'),
          orElse: () => MqttTransport.tcp,
        ),
        wsPath: j['wsPath'] ?? '/mqtt',
      );
}

/// 页面布局模式
enum PanelLayout { grid, free }

/// 自由画布的基准宽度（设计像素），所有 x/y/w/h 都按这个宽度换算
const double kDesignWidth = 360;

/// 自由画布四周留白
const double kFreePad = 12;

/// 一个页面（比如「主面板」「红外遥控器」），可各自选网格或自由画布
class PanelPage {
  String id;
  String name;
  int icon;
  PanelLayout layout;
  double canvasHeight; // 自由画布高度（设计像素）
  bool snap; // 拖动时吸附到网格
  double grid; // 网格步长
  List<PanelWidget> widgets;

  PanelPage({
    required this.id,
    this.name = '新页面',
    this.icon = 0,
    this.layout = PanelLayout.free,
    this.canvasHeight = 900,
    this.snap = true,
    this.grid = 8,
    List<PanelWidget>? widgets,
  }) : widgets = widgets ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'layout': layout.name,
        'canvasHeight': canvasHeight,
        'snap': snap,
        'grid': grid,
        'widgets': widgets.map((e) => e.toJson()).toList(),
      };

  factory PanelPage.fromJson(Map<String, dynamic> j) => PanelPage(
        id: j['id'] ?? 'p${DateTime.now().microsecondsSinceEpoch}',
        name: j['name'] ?? '新页面',
        icon: j['icon'] ?? 0,
        layout: PanelLayout.values.firstWhere(
          (e) => e.name == j['layout'],
          orElse: () => PanelLayout.grid,
        ),
        canvasHeight: (j['canvasHeight'] as num?)?.toDouble() ?? 900,
        snap: j['snap'] ?? true,
        grid: (j['grid'] as num?)?.toDouble() ?? 8,
        widgets: (j['widgets'] as List? ?? [])
            .map((e) => PanelWidget.fromJson(e))
            .toList(),
      );

  /// 网格排布 → 自由画布坐标：按原来的顺序和宽高档位自动摆放一遍，
  /// 保证切到自由画布后控件不重叠、位置和原来基本一致，之后就能随便拖。
  void autoArrangeFromGrid() {
    const gap = 8.0;
    const usable = kDesignWidth - kFreePad * 2;
    const unit = (usable - gap * 3) / 4;
    var x = kFreePad;
    var y = kFreePad;
    var rowH = 0.0;
    for (final w in widgets) {
      final cs = w.colSpan.clamp(1, 4);
      final width = unit * cs + gap * (cs - 1);
      final tall = w.type == PanelWidgetType.chart ||
          w.type == PanelWidgetType.log ||
          w.type == PanelWidgetType.joystick;
      final h = tall ? w.gridHeight() + 60 : w.gridHeight();
      if (x + width > kDesignWidth - kFreePad + 0.5) {
        x = kFreePad;
        y += rowH + gap;
        rowH = 0;
      }
      w.x = x;
      w.y = y;
      w.w = width;
      w.h = h;
      x += width + gap;
      if (h > rowH) rowH = h;
    }
    canvasHeight = (y + rowH + 72).clamp(420.0, 4000.0).toDouble();
  }
}

/// 控件类型
enum PanelWidgetType {
  group, // 分组标题
  switcher, // 开关
  button, // 按钮
  value, // 数值显示
  chart, // 曲线图（支持多序列）
  log, // 日志窗口
  slider, // 滑杆
  indicator, // 状态指示灯
  joystick, // 摇杆（双轴）
  dpad, // 方向键（上下左右 + 中键，遥控车用）
  text, // 文本 / 状态
  gauge, // 指针式仪表盘（车速表）
  camera, // 摄像头画面（MJPEG 流）
  console, // 调试台（日志 + 手动发布）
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
      return '状态灯';
    case PanelWidgetType.joystick:
      return '摇杆';
    case PanelWidgetType.dpad:
      return '方向键';
    case PanelWidgetType.text:
      return '文本/状态';
    case PanelWidgetType.gauge:
      return '仪表盘';
    case PanelWidgetType.camera:
      return '摄像头';
    case PanelWidgetType.console:
      return '调试台';
  }
}

/// 曲线里的一条线（一个订阅 + 颜色）
class ChartSeries {
  String label;
  String topic;
  String jsonPath;
  String unit;
  int color;
  double min; // 独立 Y 轴下限
  double max; // 独立 Y 轴上限
  bool autoRange;

  ChartSeries({
    this.label = '',
    this.topic = '',
    this.jsonPath = '',
    this.unit = '',
    this.color = 0xFFFFA726,
    this.min = 0,
    this.max = 100,
    this.autoRange = true,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'topic': topic,
        'jsonPath': jsonPath,
        'unit': unit,
        'color': color,
        'min': min,
        'max': max,
        'autoRange': autoRange,
      };

  factory ChartSeries.fromJson(Map<String, dynamic> j) => ChartSeries(
        label: j['label'] ?? '',
        topic: j['topic'] ?? '',
        jsonPath: j['jsonPath'] ?? '',
        unit: j['unit'] ?? '',
        color: j['color'] ?? 0xFFFFA726,
        min: (j['min'] as num?)?.toDouble() ?? 0,
        max: (j['max'] as num?)?.toDouble() ?? 100,
        autoRange: j['autoRange'] ?? true,
      );
}

/// 状态规则：把收到的值映射成显示文案 + 颜色
class ValueRule {
  String match; // 精确值；填 * 表示默认
  String text; // 显示文案，支持 {v} 占位
  int color;

  ValueRule({this.match = '', this.text = '', this.color = 0});

  Map<String, dynamic> toJson() =>
      {'match': match, 'text': text, 'color': color};

  factory ValueRule.fromJson(Map<String, dynamic> j) => ValueRule(
        match: j['match'] ?? '',
        text: j['text'] ?? '',
        color: j['color'] ?? 0,
      );
}

/// 一个可自定义控件
class PanelWidget {
  String id;
  PanelWidgetType type;
  String title;

  // 网格布局参数
  int span; // 旧字段：1=半行 2=整行（保留兼容）
  int colSpan; // 占 4 列网格的格数：1=1/4行 2=半行 3=3/4行 4=整行
  int heightLevel; // 0=超小 1=小 2=标准 3=大 4=超大

  // 自由画布参数（设计像素，画布基准宽 360）
  double x;
  double y;
  double w;
  double h;

  int color; // ARGB，0=默认主题色
  int icon; // 图标索引，0=类型默认

  String topic; // 订阅主题
  String pubTopic; // 发布主题
  String payload; // 按钮内容 / 模板 {v} {x} {y}
  String payloadOn;
  String payloadOff;
  String jsonPath;
  String valueOn;
  String unit;
  String text; // 文本内容 / 模板 {v}
  String filter;

  double min;
  double max;
  bool autoRange;
  int decimals;
  int maxPoints;
  int qos;
  bool retain;

  // 曲线多序列（为空则回退用 topic 单序列）
  List<ChartSeries> series;
  bool sharedAxis; // 多条线共用 Y 轴

  // 状态文本规则
  List<ValueRule> rules;
  double fontSize;
  int align; // 0左 1中 2右
  double titleSize; // 标题字号，0 = 自动（按卡片尺寸给默认值）
  bool axisLabels; // 曲线是否显示 Y 轴刻度数值

  // 双态外观：按钮按下/松开、开关开/关
  int colorOn; // 0 = 默认（开关=红，按钮=主题色）
  int colorOff; // 0 = 默认（开关=灰，按钮=主题色）
  String textOn; // 按钮按下时的文字（空=用标题）
  String textOff; // 按钮松开时的文字（空=用标题）
  int buttonMode; // 0=点按发送 1=按住发送（松手发 payloadOff）

  String url; // 摄像头 MJPEG 流地址
  double warnAt; // 仪表红区起点，0=自动（80% 量程）

  // 摇杆
  bool joySendContinuous; // 拖动持续发送，否则松手才发
  int joyIntervalMs; // 持续发送节流
  bool joyReturnCenter; // 松手回中
  String joyTopicX; // 可选：X 轴单独主题
  String joyTopicY;

  PanelWidget({
    required this.id,
    this.type = PanelWidgetType.button,
    this.title = '',
    this.span = 1,
    int? colSpan,
    this.heightLevel = 2,
    this.x = 0,
    this.y = 0,
    this.w = 160,
    this.h = 100,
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
    List<ChartSeries>? series,
    this.sharedAxis = false,
    List<ValueRule>? rules,
    this.fontSize = 14,
    this.align = 1,
    this.titleSize = 0,
    this.axisLabels = true,
    this.colorOn = 0,
    this.colorOff = 0,
    this.textOn = '',
    this.textOff = '',
    this.buttonMode = 0,
    this.url = '',
    this.warnAt = 0,
    this.joySendContinuous = true,
    this.joyIntervalMs = 120,
    this.joyReturnCenter = true,
    this.joyTopicX = '',
    this.joyTopicY = '',
  })  : colSpan = colSpan ?? (span >= 2 ? 4 : 2),
        series = series ?? [],
        rules = rules ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'title': title,
        'span': span,
        'colSpan': colSpan,
        'heightLevel': heightLevel,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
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
        'series': series.map((e) => e.toJson()).toList(),
        'sharedAxis': sharedAxis,
        'rules': rules.map((e) => e.toJson()).toList(),
        'fontSize': fontSize,
        'align': align,
        'titleSize': titleSize,
        'axisLabels': axisLabels,
        'colorOn': colorOn,
        'colorOff': colorOff,
        'textOn': textOn,
        'textOff': textOff,
        'buttonMode': buttonMode,
        'url': url,
        'warnAt': warnAt,
        'joySendContinuous': joySendContinuous,
        'joyIntervalMs': joyIntervalMs,
        'joyReturnCenter': joyReturnCenter,
        'joyTopicX': joyTopicX,
        'joyTopicY': joyTopicY,
      };

  factory PanelWidget.fromJson(Map<String, dynamic> j) => PanelWidget(
        id: j['id'] ?? 'w${DateTime.now().microsecondsSinceEpoch}',
        type: PanelWidgetType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => PanelWidgetType.button,
        ),
        title: j['title'] ?? '',
        span: j['span'] ?? 1,
        colSpan: j['colSpan'] ?? ((j['span'] ?? 1) >= 2 ? 4 : 2),
        heightLevel: j['heightLevel'] ?? 2,
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        w: (j['w'] as num?)?.toDouble() ?? 160,
        h: (j['h'] as num?)?.toDouble() ?? 100,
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
        series: (j['series'] as List? ?? [])
            .map((e) => ChartSeries.fromJson(e))
            .toList(),
        sharedAxis: j['sharedAxis'] ?? false,
        rules: (j['rules'] as List? ?? [])
            .map((e) => ValueRule.fromJson(e))
            .toList(),
        fontSize: (j['fontSize'] as num?)?.toDouble() ?? 14,
        align: j['align'] ?? 1,
        titleSize: (j['titleSize'] as num?)?.toDouble() ?? 0,
        axisLabels: j['axisLabels'] ?? true,
        colorOn: j['colorOn'] ?? 0,
        colorOff: j['colorOff'] ?? 0,
        textOn: j['textOn'] ?? '',
        textOff: j['textOff'] ?? '',
        buttonMode: j['buttonMode'] ?? 0,
        url: j['url'] ?? '',
        warnAt: (j['warnAt'] as num?)?.toDouble() ?? 0,
        joySendContinuous: j['joySendContinuous'] ?? true,
        joyIntervalMs: j['joyIntervalMs'] ?? 120,
        joyReturnCenter: j['joyReturnCenter'] ?? true,
        joyTopicX: j['joyTopicX'] ?? '',
        joyTopicY: j['joyTopicY'] ?? '',
      );

  /// 网格模式下的高度档位（0 迷你 → 5 特大）
  /// 迷你 36 / 超小 48 / 小 64 / 标准 84 / 大 112 / 特大 150
  static const List<double> heightLevels = [
    36.0,
    48.0,
    64.0,
    84.0,
    112.0,
    150.0
  ];

  /// 网格模式下的高度
  double gridHeight() =>
      heightLevels[heightLevel.clamp(0, heightLevels.length - 1).toInt()];

  /// 方向键 5 个键分别发送的内容，存在 payload 里用 | 分隔：上|下|左|右|中
  List<String> dpadKeys() {
    final p = payload.split('|');
    const def = ['UP', 'DOWN', 'LEFT', 'RIGHT', 'OK'];
    final out = <String>[];
    for (int i = 0; i < 5; i++) {
      final v = i < p.length ? p[i].trim() : '';
      out.add(v.isEmpty ? def[i] : v);
    }
    return out;
  }
}

/// 曲线上的一个数据点
class DataPoint {
  final int ts;
  final double v;
  const DataPoint(this.ts, this.v);

  Map<String, dynamic> toJson() => {'t': ts, 'v': v};
  factory DataPoint.fromJson(Map<String, dynamic> j) =>
      DataPoint(j['t'] ?? 0, (j['v'] as num?)?.toDouble() ?? 0);
}

/// 一条通信日志（收 / 发 / 系统）
class LogEntry {
  final int ts;
  final String dir;
  final String topic;
  final String payload;
  const LogEntry(this.ts, this.dir, this.topic, this.payload);
}

/// 旧版配置兼容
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
          .map((e) => e == 1 || e == true)));
}

class MonitorItem {
  String name, topic, unit, jsonPath;
  MonitorItem(
      {this.name = '', this.topic = '', this.unit = '', this.jsonPath = ''});
  Map<String, dynamic> toJson() =>
      {'name': name, 'topic': topic, 'unit': unit, 'jsonPath': jsonPath};
  factory MonitorItem.fromJson(Map<String, dynamic> j) => MonitorItem(
      name: j['name'] ?? '',
      topic: j['topic'] ?? '',
      unit: j['unit'] ?? '',
      jsonPath: j['jsonPath'] ?? '');
}

class CustomAction {
  String label, topic, payload;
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
        'retain': retain
      };
  factory CustomAction.fromJson(Map<String, dynamic> j) => CustomAction(
      label: j['label'] ?? '',
      topic: j['topic'] ?? '',
      payload: j['payload'] ?? '',
      qos: j['qos'] ?? 0,
      retain: j['retain'] ?? false);
}

/// 从 payload 里按 jsonPath 提取值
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

/// 应用状态规则，返回 (文案, 颜色)；color=0 表示用控件默认色
({String text, int color}) applyRules(
    List<ValueRule> rules, String value, String template) {
  var fallback = template.replaceAll('{v}', value);
  if (fallback.isEmpty) fallback = value;
  for (final r in rules) {
    if (r.match == '*') continue;
    if (r.match.trim() == value.trim()) {
      return (
        text: r.text.replaceAll('{v}', value),
        color: r.color,
      );
    }
  }
  for (final r in rules) {
    if (r.match == '*') {
      return (
        text: r.text.replaceAll('{v}', value),
        color: r.color,
      );
    }
  }
  return (text: fallback, color: 0);
}

// ---------------- 文本模板（多数据拼接） ----------------

/// 模板里可以写：
///   {v}               本控件订阅主题的值
///   {v.2}             本控件订阅值，保留 2 位小数
///   {sensors/a/temp}  任意主题的原始内容
///   {home/data:temp}  任意主题 + JSON 取值路径（等价于填 JSON 路径）
/// 未收到数据的占位会渲染成 --，不会报错。
String renderTemplate(String tpl, Map<String, String> latest,
    {String self = ''}) {
  if (!tpl.contains('{')) return tpl;
  return tpl.replaceAllMapped(RegExp(r'\{([^{}]*)\}'), (m) {
    final key = (m.group(1) ?? '').trim();
    if (key.isEmpty) return '';
    if (key == 'v') return self;
    if (key.startsWith('v.')) {
      final d = int.tryParse(key.substring(2));
      final n = double.tryParse(self.trim());
      if (d != null && n != null && d >= 0 && d <= 6) {
        return n.toStringAsFixed(d);
      }
      return self;
    }
    var topic = key;
    var path = '';
    final ix = key.indexOf(':');
    if (ix > 0) {
      topic = key.substring(0, ix).trim();
      path = key.substring(ix + 1).trim();
    }
    final raw = latest[topic];
    if (raw == null || raw.isEmpty) return '--';
    return extractValue(raw, path);
  });
}

/// 从模板里抽出所有被引用的主题，用于自动订阅
Set<String> templateTopics(String tpl) {
  final out = <String>{};
  for (final m in RegExp(r'\{([^{}]*)\}').allMatches(tpl)) {
    final key = (m.group(1) ?? '').trim();
    if (key.isEmpty || key == 'v' || key.startsWith('v.')) continue;
    var topic = key;
    final ix = key.indexOf(':');
    if (ix > 0) topic = key.substring(0, ix).trim();
    if (topic.isNotEmpty) out.add(topic);
  }
  return out;
}
