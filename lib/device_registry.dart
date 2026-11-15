// 设备注册表：从 MQTT 消息里识别在线模块，维护「设备 ID → 名字」映射。
// 兼容三种上报格式：
//   1) 新版 JSON：home/devices/announce 或 ir/living/uart 里的 TXT:DEV:{...}
//   2) 现有 ESP-01 文本：TXT:OTA:ANNOUNCE:<id>:<ip>:<ver> 等
//   3) 网关上线播报：ir/living/status 里 "online ... IP=..."
// 名字优先用 App 本地别名（deviceNames），这样即使模块还没支持改名也能先标上。
import 'dart:convert';

class KnownDevice {
  final String id;
  String name; // 模块上报的名字
  String localName; // App 本地别名
  String type;
  String ver;
  String ip;
  String mode;
  int lastSeen; // 毫秒时间戳

  KnownDevice({
    required this.id,
    this.name = '',
    this.localName = '',
    this.type = '',
    this.ver = '',
    this.ip = '',
    this.mode = '',
    int? lastSeen,
  }) : lastSeen = lastSeen ?? DateTime.now().millisecondsSinceEpoch;

  String get displayName {
    if (localName.trim().isNotEmpty) return localName.trim();
    if (name.trim().isNotEmpty) return name.trim();
    return id;
  }

  bool get online =>
      DateTime.now().millisecondsSinceEpoch - lastSeen < 120 * 1000;

  String get ago {
    final s = (DateTime.now().millisecondsSinceEpoch - lastSeen) ~/ 1000;
    if (s < 10) return '刚刚';
    if (s < 60) return '${s}秒前';
    if (s < 3600) return '${s ~/ 60}分钟前';
    return '${s ~/ 3600}小时前';
  }

  String get typeLabel {
    switch (type) {
      case 'esp01-bridge':
        return 'ESP-01 透传桥';
      case 'ir-gateway':
        return '红外网关';
      case 'key-node':
        return '八键节点';
      case 'esp32':
        return 'ESP32 网关';
      default:
        return type.isEmpty ? '未分类模块' : type;
    }
  }

  String get modeLabel {
    switch (mode) {
      case 'ota':
        return '升级窗口';
      case 'transparent':
        return '纯透传';
      case 'online':
        return '在线';
      default:
        return mode.isEmpty ? '—' : mode;
    }
  }
}

class DeviceRegistry {
  final Map<String, KnownDevice> devices = {};

  /// 改名指令：ESP-NOW 是广播，所以必须带 deviceId，只有匹配的模块才改。
  static const String cmdTopic = 'home/devices/cmd';
  static const String legacyCmdTopic = 'ir/living/uart_tx';
  static const String scanPayload = 'DEV:SCAN';
  static const String pingPayload = 'OTA:PING';

  static String renamePayload(String id, String name) =>
      'NAME|$id|${name.trim()}';

  /// 返回 true 表示注册表有变化（需要刷新 UI）。
  bool ingest(String topic, String payload) {
    var s = payload.trim();
    if (s.startsWith('TXT:')) s = s.substring(4).trim();

    // ① 新版 JSON
    if (topic == 'home/devices/announce' || s.startsWith('DEV:')) {
      final raw = s.startsWith('DEV:') ? s.substring(4).trim() : s;
      try {
        final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final id = (j['id'] ?? '').toString();
        if (id.isEmpty) return false;
        _touch(
          id,
          name: (j['name'] ?? '').toString(),
          type: (j['type'] ?? '').toString(),
          ver: (j['ver'] ?? '').toString(),
          ip: (j['ip'] ?? '').toString(),
          mode: (j['mode'] ?? '').toString(),
        );
        return true;
      } catch (_) {
        return false;
      }
    }

    // ② ESP-01 文本回报
    if (s.startsWith('OTA:')) {
      final p = s.split(':');
      if (p.length >= 4) {
        final kind = p[1];
        if (kind == 'ANNOUNCE' ||
            kind == 'READY' ||
            kind == 'OFFLINE' ||
            kind == 'WIFIFAIL') {
          _touch(
            p[2],
            type: 'esp01-bridge',
            ip: p[3] == '0.0.0.0' ? '' : p[3],
            ver: p.length >= 5 ? p[4] : '',
            mode: kind == 'ANNOUNCE'
                ? 'ota'
                : (kind == 'OFFLINE' ? 'transparent' : 'transparent'),
          );
          return true;
        }
        if (kind == 'WIFICFG') {
          _touch(p[2], type: 'esp01-bridge', mode: 'transparent');
          return true;
        }
      }
    }

    // ③ 网关上线播报
    if (topic == 'ir/living/status' && s.contains('online')) {
      final m = RegExp(r'IP=([0-9.]+)').firstMatch(s);
      if (m != null) {
        final ip = m.group(1)!;
        _touch('gw-${ip.replaceAll('.', '')}',
            type: 'ir-gateway', ip: ip, mode: 'online');
        return true;
      }
    }

    // ④ 八键节点 / 天问状态心跳（没有 id，用固定 id）
    if (s.startsWith('nodes/relay1/state') || topic == 'ir/living/key') {
      _touch('kfb-8key', type: 'key-node', mode: 'transparent');
      return true;
    }
    return false;
  }

  void _touch(
    String id, {
    String name = '',
    String type = '',
    String ver = '',
    String ip = '',
    String mode = '',
  }) {
    final d = devices.putIfAbsent(id, () => KnownDevice(id: id));
    if (name.isNotEmpty) d.name = name;
    if (type.isNotEmpty) d.type = type;
    if (ver.isNotEmpty) d.ver = ver;
    if (ip.isNotEmpty) d.ip = ip;
    if (mode.isNotEmpty) d.mode = mode;
    d.lastSeen = DateTime.now().millisecondsSinceEpoch;
  }

  void applyLocalNames(Map<String, String> names) {
    for (final e in names.entries) {
      final d = devices[e.key];
      if (d != null) d.localName = e.value;
    }
  }

  List<KnownDevice> get sorted {
    final list = devices.values.toList();
    list.sort((a, b) {
      if (a.online != b.online) return a.online ? -1 : 1;
      return a.displayName.compareTo(b.displayName);
    });
    return list;
  }
}
