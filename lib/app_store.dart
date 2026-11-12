// 全局状态：多页面面板 + MQTT 通信 + 曲线历史 + 全局日志
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'models.dart';
import 'mqtt_service.dart';
import 'storage.dart';

class AppStore extends ChangeNotifier {
  MqttConfig config = MqttConfig();
  List<PanelPage> pages = [];
  int currentPage = 0;
  bool editing = false;
  bool darkMode = true;

  // 旧配置（兼容旧版导入导出）
  List<RelayDevice> relays = [];
  List<MonitorItem> monitors = [];
  List<CustomAction> actions = [];

  final Map<String, String> latest = {};
  final Map<String, List<DataPoint>> history = {};
  final List<LogEntry> logs = [];

  String status = '未连接';
  bool connected = false;

  final MqttService _mqtt = MqttService();

  AppStore() {
    _mqtt.onMessage = _onMessage;
    _mqtt.onStatus = _onStatus;
  }

  PanelPage get page => pages.isEmpty
      ? PanelPage(id: '_empty', name: '', layout: PanelLayout.grid)
      : pages[currentPage.clamp(0, pages.length - 1)];

  List<PanelWidget> get widgets => page.widgets;

  // ---------------- 默认页面 ----------------
  List<PanelPage> defaultPages() {
    int i = 0;
    String id() => 'd${i++}';
    final main = PanelPage(
      id: 'page_main',
      name: '主面板',
      layout: PanelLayout.grid,
      widgets: [
        PanelWidget(
            id: id(),
            type: PanelWidgetType.group,
            title: '四路继电器',
            text: '节点 relay1 · 主题 cmd/relay1',
            span: 2,
            heightLevel: 0),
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
            colSpan: 2,
            heightLevel: 1),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.button,
            title: '全部关闭',
            pubTopic: 'cmd/relay1',
            payload: 'JDQalloff',
            color: 0xFF607D8B,
            colSpan: 2,
            heightLevel: 1),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.group,
            title: '环境传感器',
            text: '网关板载 DHT22',
            span: 2,
            heightLevel: 0),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.value,
            title: '温度',
            topic: 'sensors/dht22/temperature',
            unit: '°C',
            decimals: 1,
            color: 0xFFFFA726),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.value,
            title: '湿度',
            topic: 'sensors/dht22/humidity',
            unit: '%',
            decimals: 1,
            color: 0xFF42A5F5),
        PanelWidget(
          id: id(),
          type: PanelWidgetType.chart,
          title: '温湿度曲线',
          span: 2,
          heightLevel: 3,
          color: 0xFFFFA726,
          maxPoints: 120,
          series: [
            ChartSeries(
                label: '温度',
                topic: 'sensors/dht22/temperature',
                unit: '°C',
                color: 0xFFFFA726),
            ChartSeries(
                label: '湿度',
                topic: 'sensors/dht22/humidity',
                unit: '%',
                color: 0xFF42A5F5),
          ],
        ),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.log,
            title: '消息日志',
            span: 2,
            heightLevel: 3),
      ],
    );

    // 遥控器示例页：自由画布 + 小按钮，演示红外/摇杆怎么用
    final remote = PanelPage(
      id: 'page_remote',
      name: '遥控器',
      layout: PanelLayout.free,
      canvasHeight: 760,
      snap: true,
      grid: 8,
      widgets: [
        PanelWidget(
            id: id(),
            type: PanelWidgetType.text,
            title: '红外遥控器',
            text: '点编辑模式可自由拖动摆放',
            x: 12,
            y: 8,
            w: 336,
            h: 44,
            fontSize: 17,
            align: 1,
            color: 0xFF26C6DA),
        for (int r = 0; r < 3; r++)
          for (int c = 0; c < 3; c++)
            PanelWidget(
              id: id(),
              type: PanelWidgetType.button,
              title: '${r * 3 + c + 1}',
              pubTopic: 'cmd/ir1',
              payload: 'KEY_${r * 3 + c + 1}',
              x: 24 + c * 108,
              y: 70 + r * 68,
              w: 96,
              h: 56,
              heightLevel: 0,
              color: 0xFF42A5F5,
            ),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.joystick,
            title: '方向摇杆',
            pubTopic: 'cmd/car1',
            payload: '{"x":{x},"y":{y}}',
            x: 16,
            y: 290,
            w: 328,
            h: 220,
            color: 0xFFAB47BC),
        PanelWidget(
            id: id(),
            type: PanelWidgetType.text,
            title: '连接状态',
            topic: 'broker/status',
            text: '网关: {v}',
            x: 16,
            y: 530,
            w: 328,
            h: 56,
            fontSize: 15,
            rules: [
              ValueRule(match: 'online', text: '网关在线', color: 0xFF66BB6A),
              ValueRule(match: '*', text: '网关离线 / 未知: {v}', color: 0xFFEF5350),
            ]),
      ],
    );

    return [main, remote];
  }

  // ---------------- 持久化 ----------------
  Future<void> load() async {
    final j = await AppStorage.load();
    if (j.isEmpty) {
      pages = defaultPages();
      currentPage = 0;
    } else {
      config = MqttConfig.fromJson(j['config'] ?? {});
      darkMode = j['darkMode'] ?? true;
      pages = (j['pages'] as List? ?? [])
          .map((e) => PanelPage.fromJson(e))
          .toList();
      // 旧配置迁移：老版本只有 widgets，包成主面板 + 补一个遥控器示例页
      if (pages.isEmpty) {
        final old = (j['widgets'] as List? ?? [])
            .map((e) => PanelWidget.fromJson(e))
            .toList();
        if (old.isEmpty) {
          pages = defaultPages();
        } else {
          _upgradeOldWidgets(old);
          final defs = defaultPages();
          pages = [
            PanelPage(
                id: 'page_main',
                name: '主面板',
                layout: PanelLayout.grid,
                widgets: old),
            defs[1], // 遥控器示例页
          ];
        }
      }
      currentPage = j['currentPage'] ?? 0;
      if (currentPage >= pages.length) currentPage = 0;
      // 一次性升级：老版本（无 schema）补齐遥控器示例页 + 曲线双序列
      if (j['schema'] == null || (j['schema'] as num) < 2) {
        _upgradeAllPages(pages);
        save(); // 立刻写入 schema=2，下次启动不再重复升级
      }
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

  /// 对已经是 pages 格式的旧配置做一次性升级
  void _upgradeAllPages(List<PanelPage> list) {
    for (final p in list) {
      _upgradeOldWidgets(p.widgets);
    }
    // 没有遥控器示例页就补一个（只做一次，用户之后删掉不会被强行加回）
    if (list.length == 1) {
      final defs = defaultPages();
      list.add(defs[1]);
    }
  }

  /// 把旧版单线曲线升级成温湿度双序列（用户覆盖安装后能直接看到新功能）
  void _upgradeOldWidgets(List<PanelWidget> old) {
    for (final w in old) {
      if (w.type == PanelWidgetType.chart && w.series.isEmpty) {
        final t = w.topic.trim();
        if (t.contains('temperature')) {
          w.title = '温湿度曲线';
          w.series = [
            ChartSeries(
                label: '温度', topic: t, unit: '°C', color: 0xFFFFA726),
            ChartSeries(
                label: '湿度',
                topic: t.replaceAll('temperature', 'humidity'),
                unit: '%',
                color: 0xFF42A5F5),
          ];
        } else {
          w.series = [
            ChartSeries(
                label: w.title.isEmpty ? '曲线' : w.title,
                topic: t,
                jsonPath: w.jsonPath,
                unit: w.unit,
                color: w.color == 0 ? 0xFFFFA726 : w.color),
          ];
        }
      }
    }
  }

  Future<void> save() async => AppStorage.save(toJson());

  Map<String, dynamic> toJson() => {
        'schema': 2,
        'config': config.toJson(),
        'darkMode': darkMode,
        'currentPage': currentPage,
        'pages': pages.map((e) => e.toJson()).toList(),
        'relays': relays.map((e) => e.toJson()).toList(),
        'monitors': monitors.map((e) => e.toJson()).toList(),
        'actions': actions.map((e) => e.toJson()).toList(),
        'history': history.map((k, v) =>
            MapEntry(k, v.take(300).map((e) => e.toJson()).toList())),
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

  /// 收集所有页面里所有控件（含曲线多序列）要订阅的主题
  Set<String> subscribeTopics() {
    final s = <String>{};
    for (final p in pages) {
      for (final w in p.widgets) {
        if (w.topic.trim().isNotEmpty) s.add(w.topic.trim());
        for (final c in w.series) {
          if (c.topic.trim().isNotEmpty) s.add(c.topic.trim());
        }
      }
    }
    return s;
  }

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

  void _onStatus(bool c) {
    connected = c;
    status = c ? '已连接' : '未连接';
    _addLog('sys', 'broker', c ? '连接建立' : '连接断开');
    notifyListeners();
  }

  void _onMessage(String topic, String payload) {
    latest[topic] = payload;
    _addLog('in', topic, payload);

    // 找到所有引用该主题的曲线序列 / 数值控件，按其 jsonPath 记点
    final paths = <String>{};
    for (final p in pages) {
      for (final w in p.widgets) {
        if (w.type == PanelWidgetType.chart) {
          for (final c in w.series) {
            if (c.topic.trim() == topic) paths.add(c.jsonPath);
          }
          if (w.series.isEmpty && w.topic.trim() == topic) {
            paths.add(w.jsonPath);
          }
        } else if (w.type == PanelWidgetType.value &&
            w.topic.trim() == topic) {
          paths.add(w.jsonPath);
        }
      }
    }
    if (paths.isNotEmpty) {
      final list = history.putIfAbsent(topic, () => <DataPoint>[]);
      for (final path in paths) {
        final key = path.isEmpty ? topic : '$topic::$path';
        final target = history.putIfAbsent(key, () => <DataPoint>[]);
        final v = parseDouble(payload, path);
        if (v != null) {
          target.add(DataPoint(DateTime.now().millisecondsSinceEpoch, v));
          if (target.length > 320) target.removeAt(0);
        }
      }
      if (list.isEmpty) history.remove(topic);
    }
    notifyListeners();
    save();
  }

  /// 取某个主题+路径的历史曲线
  List<DataPoint> seriesPoints(String topic, String jsonPath) {
    if (jsonPath.isEmpty) {
      final direct = history[topic];
      if (direct != null && direct.isNotEmpty) return direct;
    }
    return history['$topic::$jsonPath'] ?? <DataPoint>[];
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

  // ---------------- 页面管理 ----------------
  void switchPage(int i) {
    if (i < 0 || i >= pages.length) return;
    currentPage = i;
    save();
    notifyListeners();
  }

  void addPage(String name, PanelLayout layout) {
    pages.add(PanelPage(
      id: 'p${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      layout: layout,
    ));
    currentPage = pages.length - 1;
    save();
    notifyListeners();
  }

  void renamePage(int i, String name) {
    if (i < 0 || i >= pages.length) return;
    pages[i].name = name;
    save();
    notifyListeners();
  }

  void setPageLayout(int i, PanelLayout layout) {
    if (i < 0 || i >= pages.length) return;
    pages[i].layout = layout;
    save();
    notifyListeners();
  }

  void setPageSnap(int i, bool v) {
    if (i < 0 || i >= pages.length) return;
    pages[i].snap = v;
    save();
    notifyListeners();
  }

  void setCanvasHeight(int i, double v) {
    if (i < 0 || i >= pages.length) return;
    pages[i].canvasHeight = v.clamp(400, 4000);
    save();
    notifyListeners();
  }

  void removePage(int i) {
    if (pages.length <= 1 || i < 0 || i >= pages.length) return;
    pages.removeAt(i);
    if (currentPage >= pages.length) currentPage = pages.length - 1;
    save();
    notifyListeners();
  }

  void movePage(int from, int to) {
    if (from < 0 || from >= pages.length) return;
    final p = pages.removeAt(from);
    var t = to.clamp(0, pages.length);
    pages.insert(t, p);
    currentPage = t;
    save();
    notifyListeners();
  }

  // ---------------- 控件增删改 ----------------
  void addWidget(PanelWidget w) {
    page.widgets.add(w);
    subscribeTopic(w.topic);
    for (final c in w.series) {
      subscribeTopic(c.topic);
    }
    save();
    notifyListeners();
  }

  void updateWidget(PanelWidget old, PanelWidget w) {
    final i = page.widgets.indexOf(old);
    if (i < 0) {
      addWidget(w);
      return;
    }
    page.widgets[i] = w;
    subscribeTopic(w.topic);
    for (final c in w.series) {
      subscribeTopic(c.topic);
    }
    save();
    notifyListeners();
  }

  /// 控件参数被外部直接修改后，触发保存 + 刷新
  void applyWidgetChange() {
    save();
    notifyListeners();
  }

  void removeWidget(PanelWidget w) {    page.widgets.remove(w);
    save();
    notifyListeners();
  }

  void moveWidget(int from, int to) {
    if (from < 0 || from >= page.widgets.length) return;
    final w = page.widgets.removeAt(from);
    var t = to.clamp(0, page.widgets.length);
    page.widgets.insert(t, w);
    save();
    notifyListeners();
  }

  /// 自由画布：移动控件位置（拖动中不写盘，结束时再 save）
  void setWidgetRect(PanelWidget w, double x, double y,
      {bool persist = false}) {
    w.x = x;
    w.y = y;
    if (persist) save();
    notifyListeners();
  }

  void setWidgetSize(PanelWidget w, double width, double height,
      {bool persist = false}) {
    w.w = width.clamp(36, 360);
    w.h = height.clamp(28, 900);
    if (persist) save();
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

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  Future<void> resetToDefault() async {
    pages = defaultPages();
    currentPage = 0;
    refreshSubscriptions();
    await save();
    notifyListeners();
  }

  void setAutoConnect(bool v) {
    config.autoConnect = v;
    save();
    notifyListeners();
  }

  // ---------------- 旧版继电器方法 ----------------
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
      pages = (j['pages'] as List? ?? [])
          .map((e) => PanelPage.fromJson(e))
          .toList();
      if (pages.isEmpty) {
        final old = (j['widgets'] as List? ?? [])
            .map((e) => PanelWidget.fromJson(e))
            .toList();
        if (old.isEmpty) {
          pages = defaultPages();
        } else {
          _upgradeOldWidgets(old);
          final defs = defaultPages();
          pages = [
            PanelPage(
                id: 'page_main',
                name: '主面板',
                layout: PanelLayout.grid,
                widgets: old),
            defs[1],
          ];
        }
      }
      currentPage = (j['currentPage'] ?? 0).clamp(0, pages.length - 1);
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
