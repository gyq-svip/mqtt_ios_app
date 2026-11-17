// 全局状态：多页面面板 + MQTT 通信 + 曲线历史 + 全局日志
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'models.dart';
import 'mqtt_service.dart';
import 'net_diag.dart';
import 'storage.dart';
import 'device_registry.dart';

class AppStore extends ChangeNotifier {
  MqttConfig config = MqttConfig();
  List<PanelPage> pages = [];
  int currentPage = 0;
  bool editing = false;
  bool darkMode = true;

  /// 全局字号缩放（1.0 标准；日志、面板、按钮一起放大，方便看）
  double uiScale = 1.0;

  void setUiScale(double v) {
    uiScale = v.clamp(0.9, 1.6);
    save();
    notifyListeners();
  }

  /// 点控件时给一下震动反馈（可在设置里关）
  bool haptics = true;

  /// 面板上左右滑动切换页面
  bool swipePages = true;

  // ---- 管理页数据 ----
  List<ScheduledTask> tasks = [];
  List<Scene> scenes = [];
  List<OpRecord> ops = [];
  List<IrCode> irCodes = [];

  /// 红外节点主题前缀（学到的编码按这个节点发送）
  String irNode = 'ir/living';

  Timer? _taskTimer;
  bool _runningTasks = false;

  /// 后台常驻（Android 前台服务，锁屏/切后台也不掉线）
  bool keepAlive = false;

  /// 是否已经做过「网络权限预授权」（只自动做一次，之后可在设置里手动再申请）
  bool networkPrimed = false;

  // 旧配置（兼容旧版导入导出）
  List<RelayDevice> relays = [];
  List<MonitorItem> monitors = [];
  List<CustomAction> actions = [];

  final Map<String, String> latest = {};
  /// 每个主题"收到过多少条消息"的计数。
  /// 用于判断"又来了一条新消息"——不能靠比对 payload 内容，
  /// 否则同一个红外按键重复学习时内容相同，会被误判为"没有新消息"
  /// （红外学习不自动保存就是这个原因）。
  final Map<String, int> topicSeq = {};
  final Map<String, List<DataPoint>> history = {};
  final List<LogEntry> logs = [];

  /// 设备管理：在线模块注册表 + App 本地别名（重启不丢）
  final DeviceRegistry deviceRegistry = DeviceRegistry();
  final Map<String, String> deviceNames = {};
  bool _deviceSubscribed = false;

  String status = '未连接';
  bool connected = false;

  /// 最近一次连接失败的原因（已翻译成中文提示）
  String lastError = '';

  /// socket / MQTT 层的原始错误（翻译前），排查时最有价值
  String lastRawError = '';
  String retryHint = '';

  /// 当前连接目标（给界面显示，例如 192.168.71.89:1883 / ws://xxx:8083/mqtt）
  String get endpoint => config.endpoint;

  final MqttService _mqtt = MqttService();

  // ---- 自动重试：iOS 的「本地网络」弹窗会让第一次连接失败，
  //      用户点「允许」后必须再连一次，否则会一直显示"连接失败"。
  Timer? _retryTimer;
  int _retryCount = 0;
  bool _connecting = false;
  bool _manualDisconnect = false;
  static const int _maxRetry = 30;
  static const Duration _retryGap = Duration(seconds: 5);

  AppStore() {
    _mqtt.onMessage = _onMessage;
    _mqtt.onStatus = _onStatus;
    // 设备 ID 从「gw-<IP>」升级成「gw-<MAC>」后，把本地起的名字跟着搬过去
    deviceRegistry.onIdMigrated = _migrateDeviceName;
  }

  void _migrateDeviceName(String oldId, String newId) {
    final n = deviceNames.remove(oldId);
    if (n != null && n.trim().isNotEmpty) {
      deviceNames[newId] = n;
      _saveSoon();
    }
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    _taskTimer?.cancel();
    _saveTimer?.cancel();
    _learnModeTimer?.cancel();
    super.dispose();
  }

  Timer? _saveTimer;

  /// 操作记录这类高频写入做点防抖，别每次都整份落盘
  void _saveSoon() {
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1200), () => save());
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  /// 把 socket 错误翻译成可执行的提示（公开给设置页的 TCP 自检复用）
  String friendlyError(String raw) {
    final s = raw.toLowerCase();
    // 精确取 errno 数字（别用 contains('errno = 1')，会误命中 13/51/61）
    final m = RegExp(r'errno\s*[=:]?\s*(\d+)').firstMatch(s);
    final code = m == null ? -1 : int.tryParse(m.group(1)!) ?? -1;
    if (s.contains('operation not permitted') || code == 1) {
      return '本地网络权限未生效（errno 1）：设置 → 隐私与安全性 → 本地网络 → '
          '把本 App 开关关一次再打开，然后杀掉 App 后台重开';
    }
    if (s.contains('connection refused') || code == 61) {
      return 'Broker 拒绝了连接：检查 ${config.endpoint} 上的 MQTT 服务是否启动'
          '（WebSocket 方式还要确认 broker 开了 ws 监听，EMQX 默认 8083）';
    }
    // iOS 上「本地网络」权限没落到 App 上时，系统经常不给 errno 1，
    // 而是直接报 51 Network is unreachable / 65 No route to host。
    // 所以不能再简单翻译成"网段不对"（手机 IP 明明是 192.168.71.x）。
    if (s.contains('no route to host') || s.contains('network is unreachable') ||
        code == 51 || code == 65) {
      return '连接被系统判定为不可达（errno $code，目标 ${config.endpoint}）。'
          'iOS 上最常见的原因其实是「本地网络」权限没落到本 App：\n'
          '① 设置 → 隐私与安全性 → 本地网络 → 本 App 开关关一次再打开\n'
          '② 杀掉 App 后台重开；仍不行就删 App、重启 iPhone、重装后首次打开点「允许」\n'
          '③ 懒得折腾权限？设置里把传输方式改成 WebSocket/WSS 并指向公网 broker，'
          '或直接用「扫描局域网 Broker」确认地址';
    }
    if (s.contains('timed out') || s.contains('timeout') || code == 60) {
      return '连接超时（errno 60）：多为本地网络权限拦截或授权弹窗挂起；'
          '确认「本地网络」开关已打开，杀后台重开';
    }
    if (s.contains('host is down') || code == 64) {
      return '网关不在线：确认 ${config.host} 设备已通电并连上 WiFi';
    }
    return raw.isEmpty ? '未知原因（面板加个「调试台」控件可看收发日志）' : raw;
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
      // 主面板也走自由画布：控件可任意拖动、拖右下角改大小
      layout: PanelLayout.free,
      snap: true,
      grid: 8,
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

    // 把上面的网格档位换算成自由画布坐标
    main.autoArrangeFromGrid();

    // 遥控车示例页：状态条 + 十字方向键 + 摇杆 + 一排小按钮 + 速度滑杆
    int ri = 0;
    String rid() => 'r${ri++}';
    final remote = PanelPage(
      id: 'page_remote',
      name: '遥控器',
      layout: PanelLayout.free,
      canvasHeight: 566,
      snap: true,
      grid: 8,
      widgets: [
        // 顶部提示条（不订阅主题，纯说明）
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.text,
            title: '遥控车',
            text: '遥控车 · 按住方向键 / 拖摇杆',
            x: 12,
            y: 8,
            w: 336,
            h: 36,
            fontSize: 14,
            align: 1,
            color: 0xFF26C6DA),
        // 指针车速表（订阅车速主题，示例用 demo/car/speed）
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.gauge,
            title: '车速',
            topic: 'demo/car/speed',
            min: 0,
            max: 120,
            unit: 'km/h',
            decimals: 0,
            x: 12,
            y: 50,
            w: 150,
            h: 152,
            titleSize: 11,
            color: 0xFF26C6DA),
        // 十字方向键（按住一直走，松手发 STOP）
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.dpad,
            title: '方向',
            pubTopic: 'cmd/car1',
            payload: 'UP|DOWN|LEFT|RIGHT|OK',
            payloadOff: 'STOP',
            x: 176,
            y: 50,
            w: 168,
            h: 152,
            titleSize: 11,
            color: 0xFF26C6DA),
        // 双轴摇杆（走 MQTT 的 x/y 连续量）
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.joystick,
            title: '摇杆',
            pubTopic: 'cmd/car1',
            payload: '{"x":{x},"y":{y}}',
            joyIntervalMs: 120,
            x: 12,
            y: 210,
            w: 336,
            h: 176,
            titleSize: 12,
            color: 0xFFAB47BC),
        // 一排小按钮：迷你尺寸，正好演示「按钮能多小」
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.button,
            title: '停车',
            pubTopic: 'cmd/car1',
            payload: 'STOP',
            x: 12,
            y: 394,
            w: 104,
            h: 46,
            heightLevel: 0,
            color: 0xFFEF5350),
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.button,
            title: '喇叭',
            pubTopic: 'cmd/car1',
            payload: 'BEEP',
            x: 124,
            y: 394,
            w: 104,
            h: 46,
            heightLevel: 0,
            color: 0xFFFFA726),
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.button,
            title: '灯光',
            pubTopic: 'cmd/car1',
            payload: 'LIGHT',
            x: 236,
            y: 394,
            w: 104,
            h: 46,
            heightLevel: 0,
            color: 0xFF42A5F5),
        // 速度滑杆
        PanelWidget(
            id: rid(),
            type: PanelWidgetType.slider,
            title: '速度',
            pubTopic: 'cmd/car1',
            payload: 'SPD_{v}',
            min: 0,
            max: 100,
            unit: '%',
            decimals: 0,
            x: 12,
            y: 448,
            w: 336,
            h: 62,
            titleSize: 12,
            color: 0xFF66BB6A),
      ],
    );

    return [main, remote];
  }

  // ---------------- 持久化 ----------------
  Future<void> load() async {
    final j = await AppStorage.load();
    if (j.isEmpty) {
      pages = defaultPages();
      scenes = _sampleScenes();
      currentPage = 0;
    } else {
      config = MqttConfig.fromJson(j['config'] ?? {});
      darkMode = j['darkMode'] ?? true;
      uiScale = (j['uiScale'] as num?)?.toDouble() ?? 1.0;
      haptics = j['haptics'] ?? true;
      swipePages = j['swipePages'] ?? true;
      keepAlive = j['keepAlive'] ?? false;
      networkPrimed = j['networkPrimed'] ?? false;
      irNode = j['irNode'] ?? 'ir/living';
      deviceNames.clear();
      deviceNames.addAll(Map<String, String>.from(j['deviceNames'] ?? {}));
      deviceRegistry.applyLocalNames(deviceNames);
      tasks = (j['tasks'] as List? ?? [])
          .map((e) => ScheduledTask.fromJson(e))
          .toList();
      scenes =
          (j['scenes'] as List? ?? []).map((e) => Scene.fromJson(e)).toList();
      ops = (j['ops'] as List? ?? []).map((e) => OpRecord.fromJson(e)).toList();
      irCodes =
          (j['irCodes'] as List? ?? []).map((e) => IrCode.fromJson(e)).toList();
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
      // 一次性升级：v2 补遥控器示例页 + 曲线双序列；v3 网格页全部换成自由画布；
      // v4 把没动过的遥控器示例页换成「遥控车」布局（方向键 + 摇杆 + 小按钮 + 滑杆）
      final schema = (j['schema'] as num?)?.toInt() ?? 0;
      var migrated = false;
      if (schema < 3) {
        if (schema < 2) _upgradeAllPages(pages);
        for (final p in pages) {
          if (p.layout == PanelLayout.grid) {
            p.layout = PanelLayout.free;
            p.autoArrangeFromGrid();
          }
        }
        migrated = true;
      }
      if (schema < 4) {
        if (_refreshRemoteDemo(pages)) migrated = true;
      }
      // v5：遥控器示例页加入指针车速表；曲线/文本/按钮等控件新增字段都是可选，
      //     老配置读进来会自动补默认值，不需要额外转换。
      if (schema < 5) {
        if (_refreshRemoteDemo(pages)) migrated = true;
      }
      if (migrated) save(); // 立刻写入新 schema，下次启动不再重复升级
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
    _startTaskTimer();
    notifyListeners();
  }

  /// 首次安装给两个能直接用的示例场景（不会自己执行，点一下才跑）
  List<Scene> _sampleScenes() => [
        Scene(id: 'sc_home', name: '回家', steps: [
          ActionStep(topic: 'cmd/relay1', payload: 'JDQaon'),
          ActionStep(topic: 'cmd/relay1', payload: 'JDQbon', delayMs: 400),
        ]),
        Scene(id: 'sc_leave', name: '离家', steps: [
          ActionStep(topic: 'cmd/relay1', payload: 'JDQalloff'),
        ]),
      ];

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

  /// 把「遥控器」示例页换成遥控车布局。
  /// 只替换从没被用户加过控件的示例页（用户新增的控件 id 是 w<时间戳>），
  /// 用户自己加过、删过的页面一律不动，避免覆盖别人的布局。
  bool _refreshRemoteDemo(List<PanelPage> list) {
    final idx = list.indexWhere(
        (p) => p.id == 'page_remote' || p.name == '遥控器' || p.name == '遥控车');
    if (idx < 0) return false;
    final p = list[idx];
    // 用户自己新增的控件 id 一律是 'w<时间戳>'；只要没有这种控件，
    // 说明这页还是原样示例（最多只是拖动/改过大小），可以放心换成新布局。
    final untouched = p.widgets.isNotEmpty &&
        p.widgets.every((w) => !w.id.startsWith('w'));
    if (!untouched) return false;
    final demo = defaultPages().firstWhere((e) => e.id == 'page_remote');
    p.widgets = demo.widgets;
    p.canvasHeight = demo.canvasHeight;
    p.layout = demo.layout;
    return true;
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
        'schema': 6,
        'config': config.toJson(),
        'darkMode': darkMode,
        'uiScale': uiScale,
        'haptics': haptics,
        'swipePages': swipePages,
        'keepAlive': keepAlive,
        'networkPrimed': networkPrimed,
        'irNode': irNode,
        'deviceNames': deviceNames,
        'currentPage': currentPage,
        'pages': pages.map((e) => e.toJson()).toList(),
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'scenes': scenes.map((e) => e.toJson()).toList(),
        'ops': ops.take(400).map((e) => e.toJson()).toList(),
        'irCodes': irCodes.map((e) => e.toJson()).toList(),
        'relays': relays.map((e) => e.toJson()).toList(),
        'monitors': monitors.map((e) => e.toJson()).toList(),
        'actions': actions.map((e) => e.toJson()).toList(),
        'history': history.map((k, v) =>
            MapEntry(k, v.take(300).map((e) => e.toJson()).toList())),
      };

  // ---------------- 连接 / 订阅 ----------------
  /// manual=true 表示用户手动点连接，重置重试计数并立即连
  Future<void> connect({bool manual = false}) async {
    if (manual) {
      _manualDisconnect = false;
      _retryCount = 0;
    }
    if (_connecting) return;
    _connecting = true;
    _cancelRetry();
    status = '连接中…';
    retryHint = '';
    notifyListeners();

    // 连 MQTT 之前先探一次 TCP：iOS「本地网络」权限没生效时，这一层就能拿到
    // 准确 errno（比 mqtt_client 抛出的异常清楚得多），用户不用再手动点诊断。
    final probe = await NetDiag.tcpProbe(config.host, config.port,
        timeout: const Duration(seconds: 3));
    if (!probe.ok) {
      _connecting = false;
      status = '连接失败';
      lastRawError = probe.text;
      lastError = friendlyError(probe.text);
      _addLog('sys', 'broker', '网络预检失败（${config.endpoint}）：${probe.text}');
      _scheduleRetry();
      notifyListeners();
      return;
    }

    final ok = await _mqtt.connect(config);
    _connecting = false;
    if (ok) {
      lastError = '';
      lastRawError = '';
      retryHint = '';
      _retryCount = 0;
      _addLog('sys', 'broker', '已连接 ${config.endpoint}');
      _deviceSubscribed = false;
      for (final t in subscribeTopics()) {
        _mqtt.subscribe(t);
      }
      _mqtt.subscribe('broker/status');
    } else {
      status = '连接失败';
      lastRawError = _mqtt.lastError;
      // TCP 已经通了，说明网络和权限都没问题，卡在 MQTT 协议层/账号层
      lastError = '网络是通的（${config.endpoint} 已接受 TCP 连接），'
          '但 MQTT 握手失败：\n${friendlyError(_mqtt.lastError)}';
      _addLog('sys', 'broker',
          '连接失败（${config.endpoint}）：${_mqtt.lastError} → $lastError');
      _scheduleRetry();
    }
    notifyListeners();
  }

  void _scheduleRetry() {
    if (_manualDisconnect || _retryCount >= _maxRetry) {
      retryHint = _manualDisconnect
          ? ''
          : '已重试 $_maxRetry 次仍失败，点右上角连接按钮可再来一次';
      return;
    }
    final next = _retryCount + 1;
    retryHint = '5 秒后自动重试（第 $next/$_maxRetry 次）· 点右上角可立即重试';
    _retryTimer?.cancel();
    _retryTimer = Timer(_retryGap, () {
      _retryCount++;
      connect();
    });
  }

  /// 收集所有页面里所有控件（含曲线多序列、文本模板里的主题）要订阅的主题
  Set<String> subscribeTopics() {
    final s = <String>{};
    for (final p in pages) {
      for (final w in p.widgets) {
        if (w.topic.trim().isNotEmpty) s.add(w.topic.trim());
        for (final c in w.series) {
          if (c.topic.trim().isNotEmpty) s.add(c.topic.trim());
        }
        // 文本控件可以在一个模板里拼多个主题
        if (w.type == PanelWidgetType.text) {
          s.addAll(templateTopics(w.text));
        }
        // 调试台要看全部消息
        if (w.type == PanelWidgetType.console) s.add('#');
      }
    }
    // ★ 红外节点固定主题：编码回报 + 阶段播报 + 状态。
    //   之前漏了这两个，导致「学习」时节点把编码发回来 App 收不到、不会自动保存。
    final node = irNode.trim().isEmpty ? 'ir/living' : irNode.trim();
    s.add('$node/code');
    s.add('$node/status');
    s.add('$node/state');
    // 设备管理：透传上行（节点回报）、按键、统一设备上报主题
    s.add('$node/uart');
    s.add('$node/key');
    s.add('home/devices/#');
    // ★ 天问板把 ESP-NOW 收到的回报转到这里（八键节点的 60s 心跳就在这）
    s.add('espnow/#');   // 天问板中转的所有 ESP-NOW 上行（八键心跳在 espnow/raw）
    return s;
  }

  void refreshSubscriptions() {
    if (!connected) return;
    for (final t in subscribeTopics()) {
      _mqtt.subscribe(t);
    }
  }

  // ---------------- 设备管理 ----------------
  /// 打开设备页时补齐订阅（用通配符一次收全，避免漏掉新主题）
  void ensureDeviceSubscriptions() {
    if (!connected || _deviceSubscribed) return;
    subscribeTopic('home/devices/#');
    final node = irNode.trim().isEmpty ? 'ir/living' : irNode.trim();
    subscribeTopic('$node/#');
    subscribeTopic('espnow/#');
    _deviceSubscribed = true;
  }

  /// 扫描：让所有在线模块回报一次（广播无 ACK，连发 3 次）
  void scanDevices() {
    ensureDeviceSubscriptions();
    for (final p in [DeviceRegistry.scanPayload, DeviceRegistry.pingPayload]) {
      for (int i = 0; i < 3; i++) {
        Future.delayed(Duration(milliseconds: 150 * i), () {
          publish(DeviceRegistry.legacyCmdTopic, p);
        });
      }
    }
    publish(DeviceRegistry.cmdTopic, DeviceRegistry.scanPayload);
  }

  /// 改名：本地别名立即生效，同时把 NAME|<id>|<名字> 发给模块（双通道）
  void renameDevice(String id, String name) {
    final n = name.trim();
    if (id.isEmpty || n.isEmpty) return;
    deviceNames[id] = n;
    final d = deviceRegistry.devices.putIfAbsent(id, () => KnownDevice(id: id));
    d.localName = n;
    d.lastSeen = DateTime.now().millisecondsSinceEpoch;
    final payload = DeviceRegistry.renamePayload(id, n);
    publish(DeviceRegistry.cmdTopic, payload);
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: 150 * i), () {
        publish('ir/living/uart_tx', payload);   // 改名：网关只在这个主题处理 NAME|
      });
    }
    save();
    notifyListeners();
  }

  /// 单台设备指令（重启/探活/进升级窗口）：带 |ID，只有这台执行，其他设备不受影响。
  /// 双通道发（直连 MQTT 的网关 + 经网关转 ESP-NOW 的节点），各连发 3 次防丢。
  void sendToDevice(String id, String cmd) {
    if (id.trim().isEmpty) return;
    final payload = DeviceRegistry.targeted(cmd, id);
    publish(DeviceRegistry.cmdTopic, payload, kind: '设备', op: '$cmd → $id');
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: 150 * i), () {
        publish(DeviceRegistry.legacyCmdTopic, payload);
      });
    }
  }

  /// 广播给所有设备（旧行为，界面上要二次确认）
  void broadcastDeviceCmd(String cmd) {
    for (int i = 0; i < 3; i++) {
      Future.delayed(Duration(milliseconds: 150 * i), () {
        publish(DeviceRegistry.legacyCmdTopic, cmd);
      });
    }
  }

  void disconnect() {
    _manualDisconnect = true;
    _cancelRetry();
    retryHint = '';
    _mqtt.disconnect();
    notifyListeners();
  }
  void subscribeTopic(String t) {
    if (t.trim().isNotEmpty) _mqtt.subscribe(t.trim());
  }

  void publish(String topic, String payload,
      {bool retain = false, int qos = 0, String? op, String kind = '手动'}) {
    if (topic.trim().isEmpty) return;
    _mqtt.publish(topic.trim(), payload, retain: retain, qos: qos);
    _addLog('out', topic, payload);
    if (op != null && op.trim().isNotEmpty) {
      recordOp(kind, op, '$topic → $payload');
    }
  }

  /// 点按的触感反馈（设置里可关）
  void haptic() {
    if (!haptics) return;
    HapticFeedback.selectionClick();
  }

  // ---------------- 操作记录 ----------------
  /// 记一条「几点开关了什么」，最新的在最前
  void recordOp(String kind, String title, String detail) {
    ops.insert(
        0, OpRecord(DateTime.now().millisecondsSinceEpoch, kind, title, detail));
    if (ops.length > 400) ops.removeRange(400, ops.length);
    _saveSoon();
  }

  void clearOps() {
    ops.clear();
    save();
    notifyListeners();
  }

  /// 清掉 older 之前的记录
  void clearOpsBefore(Duration older) {
    final cut = DateTime.now().subtract(older).millisecondsSinceEpoch;
    ops.removeWhere((e) => e.ts < cut);
    save();
    notifyListeners();
  }

  // ---------------- 场景 / 定时任务 ----------------
  void addScene(Scene s) {
    scenes.add(s);
    save();
    notifyListeners();
  }

  void updateScene(Scene old, Scene s) {
    final i = scenes.indexOf(old);
    if (i < 0) {
      scenes.add(s);
    } else {
      scenes[i] = s;
    }
    save();
    notifyListeners();
  }

  void removeScene(Scene s) {
    scenes.remove(s);
    // 引用了这个场景的定时任务改回「没有动作」，避免跑空
    for (final t in tasks) {
      if (t.sceneId == s.id) t.sceneId = '';
    }
    save();
    notifyListeners();
  }

  /// 执行一个场景：按步骤依次发消息（每步可带延时）
  Future<void> runScene(Scene s, {String kind = '场景'}) async {
    for (final st in s.steps) {
      if (st.topic.trim().isEmpty) continue;
      if (st.delayMs > 0) {
        await Future.delayed(
            Duration(milliseconds: st.delayMs.clamp(0, 60000)));
      }
      publish(st.topic, st.payload);
    }
    recordOp(kind, s.name, '执行 ${s.steps.where((e) => e.topic.trim().isNotEmpty).length} 步');
    save();
    notifyListeners();
  }

  void addTask(ScheduledTask t) {
    tasks.add(t);
    save();
    notifyListeners();
  }

  void updateTask(ScheduledTask old, ScheduledTask t) {
    final i = tasks.indexOf(old);
    if (i < 0) {
      tasks.add(t);
    } else {
      tasks[i] = t;
    }
    save();
    notifyListeners();
  }

  void removeTask(ScheduledTask t) {
    tasks.remove(t);
    save();
    notifyListeners();
  }

  void setTaskEnabled(ScheduledTask t, bool v) {
    t.enabled = v;
    save();
    notifyListeners();
  }

  /// 立即执行一次（调试定时任务用，不影响下次定时）
  Future<void> runTaskNow(ScheduledTask t) async {
    final name = t.name.isEmpty ? '定时任务' : t.name;
    if (t.sceneId.isNotEmpty) {
      for (final s in scenes) {
        if (s.id == t.sceneId) {
          await runScene(s, kind: '定时');
          return;
        }
      }
    }
    if (t.topic.trim().isEmpty) return;
    publish(t.topic, t.payload, op: '定时 · $name', kind: '定时');
    save();
    notifyListeners();
  }

  /// 每 15 秒对一次表：整分钟到的任务执行一次（lastRun 防止同分钟重复）
  void _startTaskTimer() {
    _taskTimer?.cancel();
    _taskTimer = Timer.periodic(const Duration(seconds: 15), (_) => checkTasks());
    Timer(const Duration(milliseconds: 1200), checkTasks);
  }

  Future<void> checkTasks() async {
    if (_runningTasks || tasks.isEmpty) return;
    final now = DateTime.now();
    final due = tasks.where((t) => t.dueAt(now)).toList();
    if (due.isEmpty) return;
    _runningTasks = true;
    for (final t in due) {
      t.markRun(now);
      await runTaskNow(t);
    }
    _runningTasks = false;
    save();
    notifyListeners();
  }

  // ---------------- 红外编码库 ----------------
  void addIrCode(IrCode c) {
    irCodes.insert(0, c);
    if (irCodes.length > 200) irCodes.removeRange(200, irCodes.length);
    save();
    notifyListeners();
  }

  void removeIrCode(IrCode c) {
    irCodes.remove(c);
    save();
    notifyListeners();
  }

  void setIrNode(String node) {
    irNode = node.trim();
    save();
    notifyListeners();
  }

  /// 往红外节点发一条命令（cmd 主题固定 <node>/cmd）
  void irCommand(String body, {String? op}) {
    final node = irNode.trim().isEmpty ? 'ir/living' : irNode.trim();
    publish('$node/cmd', body, op: op, kind: '遥控');
  }

  /// 发一条红外编码（协议：{"cmd":"send","code":"..."}）
  void irSend(String code, {String? op}) {
    final escaped = code.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
    irCommand('{"cmd":"send","code":"$escaped"}', op: op);
  }

  /// 让节点进入学习模式（协议：{"cmd":"learn","timeout":20}）
  void irLearnStart({int seconds = 20}) {
    final node = irNode.trim().isEmpty ? 'ir/living' : irNode.trim();
    // ★ 关键：学习前必须先订阅 <node>/code，否则节点发回的编码 App 收不到、也就不会自动保存
    subscribeTopic('$node/code');
    subscribeTopic('$node/status');
    irCommand('{"cmd":"learn","timeout":$seconds}', op: '开始学习红外码');
  }

  /// 红外"学习模式"开关（不持久化，重启后默认关闭）。
  /// 开启后面板上「点」任意遥控按键 = 进入学习（而不是发送），
  /// 这样可以把一整排键连续学完，不用每次长按或进编辑页。
  /// 同时「长按」被释放出来用于「长按发射」，两件事不再打架。
  bool irLearnMode = false;

  /// 学习模式空闲多久后自动关闭（防止误开忘记关）
  static const int kLearnModeIdleSec = 180;
  Timer? _learnModeTimer;

  void toggleIrLearnMode() => setIrLearnMode(!irLearnMode);

  void setIrLearnMode(bool v) {
    if (irLearnMode == v) {
      if (v) _restartLearnTimer();
      return;
    }
    irLearnMode = v;
    if (v) {
      _restartLearnTimer();
    } else {
      _learnModeTimer?.cancel();
      _learnModeTimer = null;
    }
    notifyListeners();
  }

  /// 每学到一个键都调用一次，把"空闲自动关闭"的倒计时重新推后
  void bumpIrLearnActivity() {
    if (irLearnMode) _restartLearnTimer();
  }

  void _restartLearnTimer() {
    _learnModeTimer?.cancel();
    _learnModeTimer = Timer(const Duration(seconds: kLearnModeIdleSec), () {
      _learnModeTimer = null;
      if (!irLearnMode) return;
      irLearnMode = false;
      notifyListeners();
    });
  }

  // ---------------- 红外配置备份 / 恢复 ----------------

  /// 导出：红外库 + 每个遥控控件的按键绑定，返回一段 JSON 文本
  String exportIrBackup() {
    final data = {
      'app': 'mqtt_ir_panel',
      'v': 1,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'irNode': irNode,
      'codes': irCodes.map((e) => e.toJson()).toList(),
      'widgets': [
        for (final p in pages)
          for (final w in p.widgets)
            if (w.type == PanelWidgetType.remote || w.type == PanelWidgetType.irBtn)
              {
                'page': p.name,
                'type': w.type.name,
                'title': w.title,
                'irCode': w.irCode,
                'irHoldMs': w.irHoldMs,
                'buttons': [
                  for (final b in w.remoteButtons)
                    {
                      'role': b.role,
                      'label': b.label,
                      'code': b.code,
                      'holdMs': b.holdMs,
                    }
                ],
              }
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  /// 从备份文本恢复。返回恢复成功的条目数。
  /// 策略：只补"空着的"编码，不覆盖你现有已学好的内容（避免误操作把新学的冲掉）。
  /// [overwrite] 为 true 时改为强制覆盖。
  int importIrBackup(String text, {bool overwrite = false}) {
    final j = jsonDecode(text);
    if (j is! Map) throw const FormatException('不是有效的备份内容');
    int n = 0;

    // 1) 红外库
    for (final e in (j['codes'] as List? ?? const [])) {
      if (e is! Map) continue;
      final c = IrCode.fromJson(Map<String, dynamic>.from(e));
      if (c.code.trim().isEmpty) continue;
      final same = irCodes.where((x) => x.code == c.code).toList();
      if (same.isNotEmpty) {
        if (overwrite && c.name.isNotEmpty) same.first.name = c.name;
        continue;
      }
      irCodes.add(c);
      n++;
    }

    // 2) 遥控控件按键绑定（按 type + title 匹配现有控件）
    for (final r in (j['widgets'] as List? ?? const [])) {
      if (r is! Map) continue;
      final type = (r['type'] ?? '').toString();
      final title = (r['title'] ?? '').toString();
      final irCode = (r['irCode'] ?? '').toString();
      final irHold = (r['irHoldMs'] as num?)?.toInt() ?? 0;
      final buttons = (r['buttons'] as List? ?? const []);
      for (final p in pages) {
        for (final w in p.widgets) {
          if (w.title != title || w.type.name != type) continue;
          if (type == PanelWidgetType.irBtn.name && irCode.isNotEmpty) {
            if (overwrite || w.irCode.trim().isEmpty) {
              w.irCode = irCode;
              if (irHold > 0) w.irHoldMs = irHold;
              n++;
            }
          }
          for (final bb in buttons) {
            if (bb is! Map) continue;
            final role = (bb['role'] ?? '').toString();
            final code = (bb['code'] ?? '').toString();
            final hold = (bb['holdMs'] as num?)?.toInt() ?? 0;
            if (code.isEmpty) continue;
            for (final b in w.remoteButtons) {
              if (b.role != role) continue;
              if (overwrite || b.code.trim().isEmpty) {
                b.code = code;
                if (hold > 0) b.holdMs = hold;
                n++;
              }
            }
          }
        }
      }
    }

    if (n > 0) {
      save();
      notifyListeners();
    }
    return n;
  }

  void _onStatus(bool c) {
    connected = c;
    status = c ? '已连接' : '未连接';
    _addLog('sys', 'broker', c ? '连接建立' : '连接断开');
    if (c) {
      _cancelRetry();
      _retryCount = 0;
      lastError = '';
      lastRawError = '';
      retryHint = '';
    } else if (!_manualDisconnect && !_connecting) {
      _scheduleRetry(); // 意外掉线也自动重连
    }
    notifyListeners();
  }

  void _onMessage(String topic, String payload) {
    latest[topic] = payload;
    topicSeq[topic] = (topicSeq[topic] ?? 0) + 1;   // 每来一条就 +1，供"是否有新消息"判断
    _addLog('in', topic, payload);

    // 设备管理：从任意上行消息里识别模块上报，套用本地别名
    if (deviceRegistry.ingest(topic, payload)) {
      deviceRegistry.applyLocalNames(deviceNames);
    }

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
        } else if ((w.type == PanelWidgetType.value ||
                w.type == PanelWidgetType.gauge) &&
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
    final p = pages[i];
    final fromGrid = p.layout == PanelLayout.grid;
    p.layout = layout;
    // 网格 → 自由画布：先按原来的宽高档位自动摆一遍，避免全部堆在左上角
    if (layout == PanelLayout.free && fromGrid) p.autoArrangeFromGrid();
    save();
    notifyListeners();
  }

  /// 自由画布：内容超出画布时自动加高
  void growCanvas(double bottom) {
    final p = page;
    if (bottom > p.canvasHeight) {
      p.canvasHeight = bottom.clamp(420.0, 4000.0).toDouble();
      save();
    }
  }

  /// 画布高度自动贴合「最下面那个控件」——
  /// 之前每次改完控件都要手动去页面设置里调高度，否则底部留白一大截、
  /// 摇杆反而变成要滑动才能摸到。现在每次改动后自动算一次。
  void fitCanvas({bool persist = true}) {
    if (pages.isEmpty) return;
    if (_fitPage(page) && persist) save();
    notifyListeners();
  }

  /// 把某一页的画布高度收到「最下面那个控件 + 24」，返回是否有变化
  bool _fitPage(PanelPage p) {
    if (p.layout != PanelLayout.free) return false;
    if (p.widgets.isEmpty) {
      if (p.canvasHeight == 420) return false;
      p.canvasHeight = 420;
      return true;
    }
    var bottom = 0.0;
    for (final w in p.widgets) {
      final b = w.y + w.h;
      if (b > bottom) bottom = b;
    }
    final target = (bottom + 24).clamp(420.0, 4000.0).toDouble();
    if ((target - p.canvasHeight).abs() < 1) return false;
    p.canvasHeight = target;
    return true;
  }

  /// 按控件自带的宽度/高度档位重新自动排一遍（拖动乱了可以一键复原）
  void autoArrangePage(int i) {
    if (i < 0 || i >= pages.length) return;
    pages[i].autoArrangeFromGrid();
    save();
    notifyListeners();
  }

  void setPageSnap(int i, bool v) {
    if (i < 0 || i >= pages.length) return;
    pages[i].snap = v;
    save();
    notifyListeners();
  }

  /// 页面分类（房间 / 类型），标签栏会按分类分组显示
  void setPageCat(int i, String cat) {
    if (i < 0 || i >= pages.length) return;
    pages[i].cat = cat.trim();
    save();
    notifyListeners();
  }

  /// 现有的所有分类（保持出现顺序，去重）
  List<String> pageCats() {
    final out = <String>[];
    for (final p in pages) {
      final c = p.cat.trim();
      if (c.isEmpty) continue;
      if (!out.contains(c)) out.add(c);
    }
    return out;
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
    if (w.type == PanelWidgetType.console) subscribeTopic('#');
    for (final t in templateTopics(w.text)) {
      subscribeTopic(t);
    }
    fitCanvas(persist: false);
    save();
    notifyListeners();
  }

  /// 直接加到指定页面（复制控件 / 新控件指定页时用）
  void addWidgetToPage(int pageIndex, PanelWidget w) {
    if (pageIndex < 0 || pageIndex >= pages.length) return;
    _placeOnPage(pages[pageIndex], w);
    _fitPage(pages[pageIndex]);
    subscribeTopic(w.topic);
    for (final c in w.series) {
      subscribeTopic(c.topic);
    }
    if (w.type == PanelWidgetType.console) subscribeTopic('#');
    for (final t in templateTopics(w.text)) {
      subscribeTopic(t);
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
    for (final t in templateTopics(w.text)) {
      subscribeTopic(t);
    }
    fitCanvas(persist: false);
    save();
    notifyListeners();
  }

  /// 控件参数被外部直接修改后，触发保存 + 刷新
  void applyWidgetChange() {
    fitCanvas(persist: false);
    save();
    notifyListeners();
  }

  void removeWidget(PanelWidget w) {
    page.widgets.remove(w);
    fitCanvas(persist: false);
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

  /// 把控件移到另一页（原页面里删掉）
  void moveWidgetToPage(PanelWidget w, int target, {int? fromIndex}) {
    final src = fromIndex ?? currentPage;
    if (target < 0 || target >= pages.length || target == src) return;
    pages[src].widgets.remove(w);
    _placeOnPage(pages[target], w);
    _fitPage(pages[src]);
    _fitPage(pages[target]);
    save();
    notifyListeners();
  }

  /// 把控件复制到另一页（原页面保留），返回副本
  PanelWidget copyWidgetToPage(PanelWidget w, int target) {
    final copy = PanelWidget.fromJson(w.toJson());
    copy.id = 'w${DateTime.now().microsecondsSinceEpoch}';
    _placeOnPage(pages[target], copy);
    _fitPage(pages[target]);
    save();
    notifyListeners();
    return copy;
  }

  /// 放到目标页面已有内容的下方居中（自由画布），网格页直接追加
  void _placeOnPage(PanelPage p, PanelWidget w) {
    if (p.layout == PanelLayout.free) {
      var bottom = 12.0;
      for (final o in p.widgets) {
        final b = o.y + o.h + 8;
        if (b > bottom) bottom = b;
      }
      final maxX = kDesignWidth - w.w;
      w.x = ((kDesignWidth - w.w) / 2).clamp(0.0, maxX < 0 ? 0.0 : maxX)
          .toDouble();
      w.y = bottom;
    }
    p.widgets.add(w);
  }

  /// 自由画布：移动控件位置（拖动中不写盘，结束时再 save）
  void setWidgetRect(PanelWidget w, double x, double y,
      {bool persist = false}) {
    w.x = x;
    w.y = y;
    if (persist) {
      fitCanvas(persist: false);
      save();
    }
    notifyListeners();
  }

  void setWidgetSize(PanelWidget w, double width, double height,
      {bool persist = false}) {
    w.w = width.clamp(36, 360);
    w.h = height.clamp(28, 900);
    if (persist) {
      fitCanvas(persist: false);
      save();
    }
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

  void setHaptics(bool v) {
    haptics = v;
    save();
    notifyListeners();
  }

  void setSwipePages(bool v) {
    swipePages = v;
    save();
    notifyListeners();
  }

  void setKeepAlive(bool v) {
    keepAlive = v;
    save();
    notifyListeners();
  }

  void markNetworkPrimed() {
    if (networkPrimed) return;
    networkPrimed = true;
    save();
  }

  /// 文本控件的模板渲染（支持多主题拼接）
  String renderText(PanelWidget w) {
    final t = w.topic.trim();
    final self = t.isEmpty ? '' : extractValue(latest[t] ?? '', w.jsonPath);
    return renderTemplate(w.text, latest, self: self);
  }

  void clearHistory() {
    history.clear();
    save();
    notifyListeners();
  }

  /// 只清掉 older 之前的数据点（例如只保留最近 2 小时 / 7 天）
  void clearHistoryBefore(Duration older) {
    final cut = DateTime.now().subtract(older).millisecondsSinceEpoch;
    for (final k in history.keys.toList()) {
      final kept = history[k]!.where((p) => p.ts >= cut).toList();
      if (kept.isEmpty) {
        history.remove(k);
      } else {
        history[k] = kept;
      }
    }
    save();
    notifyListeners();
  }

  void clearLogs() {
    logs.clear();
    notifyListeners();
  }

  /// 清掉 older 之前的日志（2 小时 / 24 小时 / 7 天）
  void clearLogsBefore(Duration older) {
    final cut = DateTime.now().subtract(older).millisecondsSinceEpoch;
    logs.removeWhere((e) => e.ts < cut);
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
      uiScale = (j['uiScale'] as num?)?.toDouble() ?? 1.0;
      haptics = j['haptics'] ?? haptics;
      swipePages = j['swipePages'] ?? swipePages;
      keepAlive = j['keepAlive'] ?? keepAlive;
      irNode = j['irNode'] ?? irNode;
      deviceNames.clear();
      deviceNames.addAll(Map<String, String>.from(j['deviceNames'] ?? {}));
      deviceRegistry.applyLocalNames(deviceNames);
      tasks = (j['tasks'] as List? ?? [])
          .map((e) => ScheduledTask.fromJson(e))
          .toList();
      scenes =
          (j['scenes'] as List? ?? []).map((e) => Scene.fromJson(e)).toList();
      ops = (j['ops'] as List? ?? []).map((e) => OpRecord.fromJson(e)).toList();
      irCodes =
          (j['irCodes'] as List? ?? []).map((e) => IrCode.fromJson(e)).toList();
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
