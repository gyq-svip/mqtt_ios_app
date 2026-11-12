// 全局状态：持有配置/设备/传感器/按钮，驱动 MQTT，向 UI 广播变化。
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'models.dart';
import 'mqtt_service.dart';
import 'storage.dart';

class AppStore extends ChangeNotifier {
  MqttConfig config = MqttConfig();
  List<RelayDevice> relays = [];
  List<MonitorItem> monitors = [];
  List<CustomAction> actions = [];
  Map<String, String> latest = {}; // topic -> 最近一次 payload
  String status = '未连接';
  bool connected = false;

  final MqttService _mqtt = MqttService();

  AppStore() {
    _mqtt.onMessage = _onMessage;
    _mqtt.onStatus = _onStatus;
  }

  // ---------------- 持久化 ----------------
  Future<void> load() async {
    final j = await AppStorage.load();
    if (j.isEmpty) {
      // 首次使用给一套默认（对接你现在的网关）
      relays.add(RelayDevice(id: 'relay1', name: '4 路继电器'));
      monitors.add(MonitorItem(
          name: '网关温度', topic: 'sensors/dht22/temperature', unit: '°C'));
      monitors.add(MonitorItem(
          name: '网关湿度', topic: 'sensors/dht22/humidity', unit: '%'));
    } else {
      config = MqttConfig.fromJson(j['config'] ?? {});
      relays = (j['relays'] as List? ?? [])
          .map((e) => RelayDevice.fromJson(e))
          .toList();
      monitors = (j['monitors'] as List? ?? [])
          .map((e) => MonitorItem.fromJson(e))
          .toList();
      actions = (j['actions'] as List? ?? [])
          .map((e) => CustomAction.fromJson(e))
          .toList();
    }
    notifyListeners();
  }

  Future<void> save() async {
    final data = {
      'config': config.toJson(),
      'relays': relays.map((e) => e.toJson()).toList(),
      'monitors': monitors.map((e) => e.toJson()).toList(),
      'actions': actions.map((e) => e.toJson()).toList(),
    };
    await AppStorage.save(data);
  }

  // ---------------- 连接 ----------------
  Future<void> connect() async {
    status = '连接中…';
    notifyListeners();
    final ok = await _mqtt.connect(config);
    if (ok) {
      for (final r in relays) {
        _mqtt.subscribe('nodes/${r.id}/state');
      }
      for (final m in monitors) {
        _mqtt.subscribe(m.topic);
      }
      _mqtt.subscribe('broker/status');
    } else {
      status = '连接失败';
    }
    notifyListeners();
  }

  void disconnect() {
    _mqtt.disconnect();
  }

  void subscribeTopic(String t) => _mqtt.subscribe(t);

  void publish(String topic, String payload,
      {bool retain = false, int qos = 0}) {
    _mqtt.publish(topic, payload, retain: retain, qos: qos);
  }

  // ---------------- 消息分发 ----------------
  void _onStatus(bool c) {
    connected = c;
    status = c ? '已连接' : '未连接';
    notifyListeners();
  }

  void _onMessage(String topic, String payload) {
    latest[topic] = payload;
    // 继电器状态回显：nodes/<id>/state -> 更新对应设备
    final m = RegExp(r'^nodes/([^/]+)/state$').firstMatch(topic);
    if (m != null) {
      final id = m.group(1)!;
      RelayDevice? r;
      try {
        r = relays.firstWhere((x) => x.id == id);
      } catch (_) {
        r = null;
      }
      if (r == null) {
        r = RelayDevice(id: id);
        relays.add(r);
      }
      try {
        r.setState(jsonDecode(payload));
      } catch (_) {}
    }
    notifyListeners();
    save();
  }

  // ---------------- 继电器控制（对接 JDQ 命令） ----------------
  static const List<String> _chCmd = [
    'JDQaon', 'JDQaoff',
    'JDQbon', 'JDQboff',
    'JDQcon', 'JDQcoff',
    'JDQdon', 'JDQdoff',
  ];

  void toggleChannel(RelayDevice r, int ch, bool on) {
    r.setField(ch, on);
    publish('cmd/${r.id}', _chCmd[ch * 2 + (on ? 0 : 1)]);
    notifyListeners();
    save();
  }

  void groupOn(RelayDevice r, bool ab, bool on) {
    final cmd = ab
        ? (on ? 'JDQabon' : 'JDQaboff')
        : (on ? 'JDQcdon' : 'JDQcdoff');
    if (ab) {
      r.setField(0, on);
      r.setField(1, on);
    } else {
      r.setField(2, on);
      r.setField(3, on);
    }
    publish('cmd/${r.id}', cmd);
    notifyListeners();
    save();
  }

  void toggleGroup(RelayDevice r, bool ab) {
    final cmd = ab ? 'JDQabsw' : 'JDQcdsw';
    if (ab) {
      r.setField(0, !r.state[0]);
      r.setField(1, !r.state[1]);
    } else {
      r.setField(2, !r.state[2]);
      r.setField(3, !r.state[3]);
    }
    publish('cmd/${r.id}', cmd);
    notifyListeners();
    save();
  }

  void allOn(RelayDevice r, bool on) {
    for (int i = 0; i < 4; i++) {
      r.setField(i, on);
    }
    publish('cmd/${r.id}', on ? 'JDQallon' : 'JDQalloff');
    notifyListeners();
    save();
  }

  void toggleAll(RelayDevice r) {
    for (int i = 0; i < 4; i++) {
      r.setField(i, !r.state[i]);
    }
    publish('cmd/${r.id}', 'JDQsw');
    notifyListeners();
    save();
  }

  // ---------------- 导入 / 导出 ----------------
  Future<String> exportJson() async {
    final data = {
      'config': config.toJson(),
      'relays': relays.map((e) => e.toJson()).toList(),
      'monitors': monitors.map((e) => e.toJson()).toList(),
      'actions': actions.map((e) => e.toJson()).toList(),
    };
    return jsonEncode(data);
  }

  Future<bool> importJson(String s) async {
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      config = MqttConfig.fromJson(j['config'] ?? {});
      relays = (j['relays'] as List? ?? [])
          .map((e) => RelayDevice.fromJson(e))
          .toList();
      monitors = (j['monitors'] as List? ?? [])
          .map((e) => MonitorItem.fromJson(e))
          .toList();
      actions = (j['actions'] as List? ?? [])
          .map((e) => CustomAction.fromJson(e))
          .toList();
      notifyListeners();
      await save();
      return true;
    } catch (_) {
      return false;
    }
  }
}
