// 全局状态：通用控件面板 + MQTT 通信 + 曲线历史 + 全局日志。
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'models.dart';
import 'mqtt_service.dart';
import 'storage.dart';

class AppStore extends ChangeNotifier {
  MqttConfig config = MqttConfig();
  List<PanelWidget> widgets = [];
  bool editing = false; // 编辑模式（拖拽/删除）
  bool darkMode = true;

  // 旧配置（兼容旧版导入导出，界面不再使用）
  List<RelayDevice> relays = [];
  List<MonitorItem> monitors = [];
  List<CustomAction> actions = [];

  final Map<String, String> latest = {}; // topic -> 最新 payload
  final Map<String, List<DataPoint>> history = {}; // topic -> 曲线数据
  final List<LogEntry> logs = []; // 全局消息日志

  String status = '未连接';
  bool connected = false;

  final MqttService _mqtt = MqttService();

  AppStore() {
    _mqtt.onMessage = _onMessage;
    _mqtt.onStatus = _onStatus;
  }

  // ---------------- 默认面板（对接你现在的网关） ----------------
  List<PanelWidget> defaultWidgets() {
    int i = 0;
    String id() => 'd${i++}';
    return [
      PanelWidget(
          id: id(),
          type: PanelWidgetType.group,
          title: '四路继电器',
          text: '节点 relay1 · 主题 cmd/relay1',
          span: 2,
          ),
      for (final ch in ['A', 'B', 'C', 'D'])
        PanelWidget(
          id: id(),
          type: PanelWidgetType.switcher,
          title: '$ch 路',
          topic: 'nodes/relay1/state',
          jsonPath: ch.toLowerCase(),
          pubTopic: 'cmd/relay1',
          payloadOn: 'JDQ${ch.toLowerCase()}on',
          payloadOff: 'JDQ${ch.toLowerCase()}off',
          valueOn: '1',
          color: 0xFF26C6DA,
        ),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.button,
        title: '全部打开',
        pubTopic: 'cmd/relay1',
        payload: 'JDQallon',
        color: 0xFFEF5350,
      ),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.button,
        title: '全部关闭',
        pubTopic: 'cmd/relay1',
        payload: 'JDQalloff',
        color: 0xFF607D8B,
      ),
      PanelWidget(
          id: id(),
          type: PanelWidgetType.group,
          title: '环境传感器',
          text: '网关板载 DHT22',
          span: 2),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.value,
        title: '温度',
        topic: 'sensors/dht22/temperature',
        unit: '°C',
        decimals: 1,
        color: 0xFFFFA726,
      ),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.value,
        title: '湿度',
        topic: 'sensors/dht22/humidity',
        unit: '%',
        decimals: 1,
        color: 0xFF42A5F5,
      ),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.chart,
        title: '温度曲线',
        topic: 'sensors/dht22/temperature',
        unit: '°C',
        span: 2,
        autoRange: true,
        maxPoints: 120,
        color: 0xFFFFA726,
      ),
      PanelWidget(
        id: id(),
        type: PanelWidgetType.log,
        title: '消息日志',
        span: 2,
        filter: '',
      ),
    ];
  }

  // ---------------- 持久化 ----------------
  Future<void> load() async {
    final j = await AppStorage.load();
    if (j.isEmpty) {
      widgets = defaultWidgets();
    } else {
      config = MqttConfig.fromJson(j['config'] ?? {});
      darkMode = j['darkMode'] ?? true;
      widgets = (j['widgets'] as List? ?? [])
          .map((e) => PanelWidget.fromJson(e))
          .toList();
      if (widgets.isEmpty) widgets = defaultWidgets();
      relays = (j['relays'] as List? ?? [])
          .map((e) => RelayDevice.fromJson(e))
          .toList();
      monitors = (j['monitors'] as List? ?? [])
          .map((e) => MonitorItem.fromJson(e))
          .toList();
      actions = (j['actions'] as List? ?? [])
          .map((e) => CustomAction.fromJson(e))
          .toList();
      final h = j['history'] as Map<String, dynamic>? ?? {};
      for (final entry in h.entries) {
        history[entry.key] = (entry.value as List? ?? [])
            .map((e) => DataPoint.fromJson(e))
            .toList();
      }
    }
    notifyListeners();
  }

  Future<void> save() async {
    await AppStorage.save(toJson());
  }

  Map<String, dynamic> toJson() => {
        'config': config.toJson(),
        'darkMode': darkMode,
        'widgets': widgets.map((e) => e.toJson()).toList(),
        'relays': relays.map((e) => e.toJson()).toList(),
        'monitors': monitors.map((e) => e.toJson()).toList(),
        'actions': actions.map((e) => e.toJson()).toList(),
        'history': history.map((k, v) => MapEntry(
            k, v.take(200).map((e) => e.toJson()).toList())),
      };

  // ---------------- 连接 / 订阅 ----------------
  Future<void> connect() async {
    status = '连接中…';
    notifyListeners();
    final ok = await _mqtt.connect(config);
    if (ok) {
      _addLog('sys', 'broker', '已连接 ${config.host}:${config.port}');
      for (final t in subscribeTopics()) {
        _mqtt.subscribe(t);
      }
      _mqtt.subscribe('broker/status');
    } else {
      status = '连接失败';
      _addLog('sys', 'broker', '连接失败');
    }
    notifyListeners();
  }

  /// 所有控件需要订阅的主题（去重）
  Set<String> subscribeTopics() => widgets
      .map((w) => w.topic.trim())
      .where((t) => t.isNotEmpty)
      .toSet();

  void refreshSubscriptions() {
    if (!connected) return;
    for (final t in subscribeTopics()) {
      _mqtt.subscribe(t);
    }
  }

  void disconnect() => _mqtt.disconnect();

  void subscribeTopic(String t) {
    if (t.trim().isNotEmpty) _mqtt.subscribe(t.trim());
  }

  void publish(String topic, String payload,
      {bool retain = false, int qos = 0}) {
    _mqtt.publish(topic, payload, retain: retain, qos: qos);
    _addLog('out', topic, payload);
  }

  // ---------------- 消息分发 ----------------
  void _onStatus(bool c) {
    connected = c;
    status = c ? '已连接' : '未连接';
    _addLog('sys', 'broker', c ? '连接建立' : '连接断开');
    notifyListeners();
  }

  void _onMessage(String topic, String payload) {
    latest[topic] = payload;
    _addLog('in', topic, payload);

    // 曲线数据：只要有数值型控件订阅了这个主题就记一个点
    final needPoint = widgets.any((w) =>
        (w.type == PanelWidgetType.chart || w.type == PanelWidgetType.value) &&
        w.topic.trim() == topic);
    if (needPoint) {
      final first = widgets.firstWhere(
        (w) =>
            (w.type == PanelWidgetType.chart ||
                w.type == PanelWidgetType.value) &&
            w.topic.trim() == topic,
        orElse: () => PanelWidget(id: '_'),
      );
      final v = parseDouble(payload, first.jsonPath);
      if (v != null) {
        final list = history.putIfAbsent(topic, () => <DataPoint>[]);
        list.add(DataPoint(DateTime.now().millisecondsSinceEpoch, v));
        final limit = widgets
            .where((w) => w.type == PanelWidgetType.chart && w.topic == topic)
            .map((w) => w.maxPoints)
            .fold<int>(200, (a, b) => b > a ? b : a);
        if (list.length > limit + 20) {
          list.removeRange(0, list.length - limit);
        }
      }
    }
    notifyListeners();
    save();
  }

  void _addLog(String dir, String topic, String payload) {
    logs.add(LogEntry(DateTime.now().millisecondsSinceEpoch, dir, topic, payload));
    if (logs.length > 300) logs.removeAt(0);
  }

  List<LogEntry> logsFor(String filter) {
    final f = filter.trim().toLowerCase();
    if (f.isEmpty) return List.unmodifiable(logs);
    return logs
        .where((e) =>
            e.topic.toLowerCase().contains(f) ||
            e.payload.toLowerCase().contains(f))
        .toList();
  }

  // ---------------- 控件增删改 / 拖拽重排 ----------------
  void addWidget(PanelWidget w) {
    widgets.add(w);
    subscribeTopic(w.topic);
    save();
    notifyListeners();
  }

  void updateWidget(PanelWidget old, PanelWidget w) {
    final i = widgets.indexOf(old);
    if (i < 0) {
      addWidget(w);
      return;
    }
    widgets[i] = w;
    subscribeTopic(w.topic);
    save();
    notifyListeners();
  }

  void removeWidget(PanelWidget w) {
    widgets.remove(w);
    save();
    notifyListeners();
  }

  /// 把 from 位置的控件插到 to 位置（to 为插入后的目标下标）
  void moveWidget(int from, int to) {
    if (from < 0 || from >= widgets.length) return;
    final w = widgets.removeAt(from);
    var t = to;
    if (t < 0) t = 0;
    if (t > widgets.length) t = widgets.length;
    widgets.insert(t, w);
    save();
    notifyListeners();
  }

  void setEditing(bool v) {
    editing = v;
    notifyListeners();
  }

  void setDarkMode(bool v) {
    darkMode = v;
    save();
    notifyListeners();
  }

  void clearHistory() {
    history.clear();
    save();
    notifyListeners();
  }

  /// 用默认面板替换当前所有控件
  Future<void> resetToDefault() async {
    widgets = defaultWidgets();
    refreshSubscriptions();
    await save();
    notifyListeners();
  }

  void setAutoConnect(bool v) {
    config.autoConnect = v;
    save();
    notifyListeners();
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  // ---------------- 旧版继电器方法（兼容旧页面） ----------------
  static const List<String> _chCmd = [
    'JDQaon', 'JDQaoff', 'JDQbon', 'JDQboff',
    'JDQcon', 'JDQcoff', 'JDQdon', 'JDQdoff',
  ];

  void toggleChannel(RelayDevice r, int ch, bool on) {
    r.setField(ch, on);
    publish('cmd/${r.id}', _chCmd[ch * 2 + (on ? 0 : 1)]);
    save();
  }

  void groupOn(RelayDevice r, bool ab, bool on) {
    publish('cmd/${r.id}',
        ab ? (on ? 'JDQabon' : 'JDQaboff') : (on ? 'JDQcdon' : 'JDQcdoff'));
  }

  void toggleGroup(RelayDevice r, bool ab) {
    publish('cmd/${r.id}', ab ? 'JDQabsw' : 'JDQcdsw');
  }

  void allOn(RelayDevice r, bool on) {
    publish('cmd/${r.id}', on ? 'JDQallon' : 'JDQalloff');
  }

  void toggleAll(RelayDevice r) {
    publish('cmd/${r.id}', 'JDQsw');
  }

  // ---------------- 导入 / 导出 ----------------
  Future<String> exportJson() async => jsonEncode(toJson());

  Future<bool> importJson(String s) async {
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      config = MqttConfig.fromJson(j['config'] ?? {});
      darkMode = j['darkMode'] ?? true;
      widgets = (j['widgets'] as List? ?? [])
          .map((e) => PanelWidget.fromJson(e))
          .toList();
      if (widgets.isEmpty) widgets = defaultWidgets();
      relays = (j['relays'] as List? ?? [])
          .map((e) => RelayDevice.fromJson(e))
          .toList();
      monitors = (j['monitors'] as List? ?? [])
          .map((e) => MonitorItem.fromJson(e))
          .toList();
      actions = (j['actions'] as List? ?? [])
          .map((e) => CustomAction.fromJson(e))
          .toList();
      history.clear();
      final h = j['history'] as Map<String, dynamic>? ?? {};
      for (final entry in h.entries) {
        history[entry.key] = (entry.value as List? ?? [])
            .map((e) => DataPoint.fromJson(e))
            .toList();
      }
      refreshSubscriptions();
      notifyListeners();
      await save();
      return true;
    } catch (_) {
      return false;
    }
  }
}
