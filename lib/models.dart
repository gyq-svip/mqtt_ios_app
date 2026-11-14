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

  /// 分类 / 房间：例如「客厅」「卧室」「开关类」「传感器类」。
  /// 空表示未分类（标签栏里排在最前面）。
  String cat;
  int icon;
  PanelLayout layout;
  double canvasHeight; // 自由画布高度（设计像素）
  bool snap; // 拖动时吸附到网格
  double grid; // 网格步长
  List<PanelWidget> widgets;

  PanelPage({
    required this.id,
    this.name = '新页面',
    this.cat = '',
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
        'cat': cat,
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
        cat: j['cat'] ?? '',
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
  remote, // 红外遥控器（自定义按键网格）
  irBtn, // 单个红外按钮（点一下发射，长按去学习）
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
    case PanelWidgetType.remote:
      return '红外遥控';
    case PanelWidgetType.irBtn:
      return '红外按钮';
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

  // 红外遥控器：按键网格 + 每行几个
  List<RemoteButton> remoteButtons;
  int remoteCols;

  // 单个红外按钮：固定的发射码（点一下发，长按去学习）
  String irCode;
  // 单个红外按钮的「长按发射」时长（毫秒）。0 = 不支持长按（只发 1 帧）。
  // 只有需要长按才响应的设备（如投影仪电源）才设置，避免音量类按键被误连发。
  int irHoldMs;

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
    List<RemoteButton>? remoteButtons,
    this.remoteCols = 3,
    this.irCode = '',
    this.irHoldMs = 0,
    this.joySendContinuous = true,
    this.joyIntervalMs = 120,
    this.joyReturnCenter = true,
    this.joyTopicX = '',
    this.joyTopicY = '',
  })  : colSpan = colSpan ?? (span >= 2 ? 4 : 2),
        series = series ?? [],
        remoteButtons = remoteButtons ?? [],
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
        'remoteButtons': remoteButtons.map((e) => e.toJson()).toList(),
        'remoteCols': remoteCols,
        'irCode': irCode,
        'irHoldMs': irHoldMs,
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
        remoteButtons: (j['remoteButtons'] as List? ?? [])
            .map((e) => RemoteButton.fromJson(e))
            .toList(),
        remoteCols: j['remoteCols'] ?? 3,
        irCode: j['irCode'] ?? '',
        irHoldMs: j['irHoldMs'] ?? 0,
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

// ---------------- 红外遥控 ----------------

/// 遥控器上的一个按键：显示什么字 + 发什么红外编码（也可以是任意自定义内容）
class RemoteButton {
  String label;
  String code; // NEC:0x20DF10EF / RAW:9000,4500,... / 也可填任意 payload
  int color; // 0 = 用控件主题色
  int icon; // 图标索引，0 = 无
  String role; // 仿真遥控的标准键位：up/down/left/right/ok/menu/back/home/vol+/-/ch+/-
               // 空 = 自定义按键（排在遥控器底部的自定义区）
  /// 「长按发射」时长（毫秒）。0 = 不支持长按，只发 1 帧（普通轻点）。
  /// 只有需要长按才响应的键（如投影仪电源）才设置；音量/切换类保持 0，
  /// 否则长按会变成连续按键，反而误操作。
  int holdMs;

  RemoteButton({
    this.label = '',
    this.code = '',
    this.color = 0,
    this.icon = 0,
    this.role = '',
    this.holdMs = 0,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'code': code,
        'color': color,
        'icon': icon,
        'role': role,
        'holdMs': holdMs,
      };

  factory RemoteButton.fromJson(Map<String, dynamic> j) => RemoteButton(
        label: j['label'] ?? '',
        code: j['code'] ?? '',
        color: j['color'] ?? 0,
        icon: j['icon'] ?? 0,
        role: j['role'] ?? '',
        holdMs: j['holdMs'] ?? 0,
      );
}

/// 仿真遥控的标准键位顺序（决定渲染布局）
const List<String> kRemoteRoles = [
  'power', 'power2', // 电源（电视 / 机顶盒），并排一行
  'vol-', 'vol+', // 音量行
  'ch-', 'ch+', // 频道行
  'up', 'down', 'left', 'right', 'ok', // 方向键十字
  'menu', 'back', 'home', // 功能行
  // 数字键 0-9（3 列 × 4 行）
  'num1', 'num2', 'num3', 'num4', 'num5',
  'num6', 'num7', 'num8', 'num9', 'num0',
];

/// 标准键位的默认显示文字
String remoteRoleLabel(String role) {
  switch (role) {
    case 'power':
      return '电视电源';
    case 'power2':
      return '机顶盒电源';
    case 'num0':
      return '0';
    case 'num1':
      return '1';
    case 'num2':
      return '2';
    case 'num3':
      return '3';
    case 'num4':
      return '4';
    case 'num5':
      return '5';
    case 'num6':
      return '6';
    case 'num7':
      return '7';
    case 'num8':
      return '8';
    case 'num9':
      return '9';
    case 'up':
      return '上';
    case 'down':
      return '下';
    case 'left':
      return '左';
    case 'right':
      return '右';
    case 'ok':
      return '确定';
    case 'menu':
      return '菜单';
    case 'back':
      return '返回';
    case 'home':
      return '主页';
    case 'vol+':
      return '音量+';
    case 'vol-':
      return '音量-';
    case 'ch+':
      return '频道+';
    case 'ch-':
      return '频道-';
    default:
      return role;
  }
}

bool isStandardRole(String r) => kRemoteRoles.contains(r);

/// 常用遥控按键（新建遥控器控件时默认给这一套仿真布局，能直接看到效果）
/// 前 12 个是标准键位（role 决定在仿真遥控上的位置），可随手改编码。
/// 遥控器默认键位。
/// 注意：**不再预置任何真实红外编码**（以前写死的是三星电视的码，对别的设备完全没用，
/// 按下去发的是错的）。code 留空 = 未绑定，面板上长按该按键即可学习并自动绑定。
List<RemoteButton> defaultRemoteButtons() => [
      RemoteButton(role: 'power', label: '电视电源', color: 0xFFE53935),
      RemoteButton(role: 'power2', label: '机顶盒电源', color: 0xFFFB8C00),
      RemoteButton(role: 'vol-', label: '音量-', color: 0xFFEF5350),
      RemoteButton(role: 'vol+', label: '音量+', color: 0xFFEF5350),
      RemoteButton(role: 'ch-', label: '频道-'),
      RemoteButton(role: 'ch+', label: '频道+'),
      RemoteButton(role: 'up', label: '上'),
      RemoteButton(role: 'down', label: '下'),
      RemoteButton(role: 'left', label: '左'),
      RemoteButton(role: 'right', label: '右'),
      RemoteButton(role: 'ok', label: '确定', color: 0xFF26C6DA),
      RemoteButton(role: 'menu', label: '菜单'),
      RemoteButton(role: 'back', label: '返回'),
      RemoteButton(role: 'home', label: '主页'),
      // 数字键
      RemoteButton(role: 'num1', label: '1'),
      RemoteButton(role: 'num2', label: '2'),
      RemoteButton(role: 'num3', label: '3'),
      RemoteButton(role: 'num4', label: '4'),
      RemoteButton(role: 'num5', label: '5'),
      RemoteButton(role: 'num6', label: '6'),
      RemoteButton(role: 'num7', label: '7'),
      RemoteButton(role: 'num8', label: '8'),
      RemoteButton(role: 'num9', label: '9'),
      RemoteButton(role: 'num0', label: '0'),
    ];

/// 空调遥控模板：一键填充常用键（全部 code 为空，学完即用）。
/// 布局借用标准 role 让界面更像真空调遥控：
///   vol± = 温度±（成对大字行）、ch± = 风速±、其余排到自定义区。
/// 注意：多数空调是「全量状态码」，一个按钮 = 一个完整状态，
///      所以模式/温度各存一个按钮最可靠。
List<RemoteButton> defaultAcButtons() => [
      RemoteButton(role: 'power', label: '电源', color: 0xFFE53935),
      RemoteButton(role: 'vol-', label: '温度-', color: 0xFF42A5F5),
      RemoteButton(role: 'vol+', label: '温度+', color: 0xFFEF5350),
      RemoteButton(role: 'ch-', label: '风速-'),
      RemoteButton(role: 'ch+', label: '风速+'),
      RemoteButton(role: 'ac_cool', label: '制冷', color: 0xFF29B6F6),
      RemoteButton(role: 'ac_heat', label: '制热', color: 0xFFFF7043),
      RemoteButton(role: 'ac_dry', label: '除湿'),
      RemoteButton(role: 'ac_fan', label: '送风'),
      RemoteButton(role: 'ac_auto', label: '自动'),
      RemoteButton(role: 'ac_swing', label: '摆风'),
      RemoteButton(role: 'ac_sleep', label: '睡眠'),
      RemoteButton(role: 'ac_timer', label: '定时'),
    ];

/// 学习到的一条红外编码（本地库存）
class IrCode {
  String id;
  String name;
  String code; // 编码原文
  String node; // 学习它的节点主题前缀，例如 ir/living
  int ts;

  IrCode({
    required this.id,
    this.name = '',
    this.code = '',
    this.node = '',
    this.ts = 0,
  });

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'code': code, 'node': node, 'ts': ts};

  factory IrCode.fromJson(Map<String, dynamic> j) => IrCode(
        id: j['id'] ?? 'ir${DateTime.now().microsecondsSinceEpoch}',
        name: j['name'] ?? '',
        code: j['code'] ?? '',
        node: j['node'] ?? '',
        ts: (j['ts'] as num?)?.toInt() ?? 0,
      );
}

// ---------------- 定时任务 / 场景 / 操作记录 ----------------

/// 一步动作：往某个主题发一条内容（delay 从上一动作算起）
class ActionStep {
  String topic;
  String payload;
  int delayMs;

  ActionStep({this.topic = '', this.payload = '', this.delayMs = 0});

  Map<String, dynamic> toJson() =>
      {'topic': topic, 'payload': payload, 'delayMs': delayMs};

  factory ActionStep.fromJson(Map<String, dynamic> j) => ActionStep(
        topic: j['topic'] ?? '',
        payload: j['payload'] ?? '',
        delayMs: (j['delayMs'] as num?)?.toInt() ?? 0,
      );
}

/// 场景：一组动作（一键执行；也能被定时任务调用）
class Scene {
  String id;
  String name;
  List<ActionStep> steps;

  Scene({required this.id, this.name = '新场景', List<ActionStep>? steps})
      : steps = steps ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'steps': steps.map((e) => e.toJson()).toList(),
      };

  factory Scene.fromJson(Map<String, dynamic> j) => Scene(
        id: j['id'] ?? 'sc${DateTime.now().microsecondsSinceEpoch}',
        name: j['name'] ?? '新场景',
        steps: (j['steps'] as List? ?? [])
            .map((e) => ActionStep.fromJson(e))
            .toList(),
      );
}

/// 定时任务：每天（或指定星期）在某个时刻执行一个场景 / 一条指令
class ScheduledTask {
  String id;
  String name;
  int hour;
  int minute;

  /// 1=周一 … 7=周日；空 = 每天
  List<int> weekdays;

  bool enabled;

  /// 二选一：引用场景（sceneId 非空）或直接发一条（topic/payload）
  String sceneId;
  String topic;
  String payload;

  /// 上次执行标记（yyyy-mm-dd hh:mm），避免同一分钟内重复触发
  String lastRun;

  ScheduledTask({
    required this.id,
    this.name = '新定时',
    this.hour = 8,
    this.minute = 0,
    List<int>? weekdays,
    this.enabled = true,
    this.sceneId = '',
    this.topic = '',
    this.payload = '',
    this.lastRun = '',
  }) : weekdays = weekdays ?? [];

  String get timeText =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get repeatText {
    if (weekdays.isEmpty) return '每天';
    if (weekdays.length == 7) return '每天';
    if (weekdays.length == 5 &&
        weekdays.every((e) => e >= 1 && e <= 5)) {
      return '工作日';
    }
    final sorted = [...weekdays]..sort();
    return sorted.map((d) => kWeekdayShort[d - 1]).join('、');
  }

  /// 今天这个时刻该不该跑
  bool dueAt(DateTime now) {
    if (!enabled) return false;
    if (now.hour != hour || now.minute != minute) return false;
    if (weekdays.isNotEmpty && !weekdays.contains(now.weekday)) return false;
    return lastRun != _runKey(now);
  }

  String _runKey(DateTime now) =>
      '${now.year}-${now.month}-${now.day} ${now.hour}:${now.minute}';

  void markRun(DateTime now) => lastRun = _runKey(now);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'enabled': enabled,
        'sceneId': sceneId,
        'topic': topic,
        'payload': payload,
        'lastRun': lastRun,
      };

  factory ScheduledTask.fromJson(Map<String, dynamic> j) => ScheduledTask(
        id: j['id'] ?? 'tk${DateTime.now().microsecondsSinceEpoch}',
        name: j['name'] ?? '新定时',
        hour: (j['hour'] as num?)?.toInt() ?? 8,
        minute: (j['minute'] as num?)?.toInt() ?? 0,
        weekdays: List<int>.from(
            (j['weekdays'] as List? ?? []).map((e) => (e as num).toInt())),
        enabled: j['enabled'] ?? true,
        sceneId: j['sceneId'] ?? '',
        topic: j['topic'] ?? '',
        payload: j['payload'] ?? '',
        lastRun: j['lastRun'] ?? '',
      );
}

const List<String> kWeekdayShort = ['一', '二', '三', '四', '五', '六', '日'];
const List<String> kWeekdayFull = [
  '周一',
  '周二',
  '周三',
  '周四',
  '周五',
  '周六',
  '周日'
];

/// 一条操作记录（谁在什么时候开关了什么）
class OpRecord {
  final int ts;
  final String kind; // 手动 / 定时 / 场景 / 遥控 / 系统
  final String title;
  final String detail;

  const OpRecord(this.ts, this.kind, this.title, this.detail);

  Map<String, dynamic> toJson() =>
      {'ts': ts, 'kind': kind, 'title': title, 'detail': detail};

  factory OpRecord.fromJson(Map<String, dynamic> j) => OpRecord(
        (j['ts'] as num?)?.toInt() ?? 0,
        j['kind'] ?? '',
        j['title'] ?? '',
        j['detail'] ?? '',
      );
}
