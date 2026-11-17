// 设备注册表：从 MQTT 消息里识别在线模块，维护「设备 ID → 名字」映射。
//
// ★ 2.0 起以 MAC 为准：
//   固件上报 {"id":"gw-a1b2c3","mac":"AA:BB:CC:DD:EE:FF","ip":"192.168.71.89",...}
//   - id 由 MAC 派生，DHCP 换 IP 不会变成一台新设备；
//   - 旧固件的 id 是 gw-<IP去点>（如 gw-1921687189），收到带 MAC 的上报时
//     自动把旧记录和本地别名迁移到新 ID，不用重新命名；
//   - 同一 MAC 只保留一条记录，多播报/多通道也不会重复。
//
// 兼容三种上报格式：
//   1) 新版 JSON：home/devices/announce 或 ir/living/uart 里的 TXT:DEV:{...}
//   2) 现有 ESP-01 文本：TXT:OTA:ANNOUNCE:<id>:<ip>:<ver> 等
//   3) 网关上线播报：ir/living/status 里 "online ... IP=..."
import 'dart:convert';

class KnownDevice {
  final String id;
  String name; // 模块上报的名字
  String localName; // App 本地别名
  String type;
  String ver;
  String ip;
  String mac;
  String mode;
  int lastSeen; // 毫秒时间戳

  KnownDevice({
    required this.id,
    this.name = '',
    this.localName = '',
    this.type = '',
    this.ver = '',
    this.ip = '',
    this.mac = '',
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
    if (s < 60) return '$s秒前';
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
      case 'relay-node':
        return '四路继电器';
      case 'mqtt-broker':
        return 'MQTT 网关';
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

  /// 有 IP 就能通过 http://IP/up 升级（八键/ESP-01 进了升级窗口才有 IP）
  bool get canOta {
    final s = ip.trim();
    return s.isNotEmpty && s != '0.0.0.0';
  }

  /// 支持「重启进升级窗口」的节点
  bool get supportsOtaWindow =>
      type == 'esp01-bridge' || type == 'key-node';
}

class DeviceRegistry {
  final Map<String, KnownDevice> devices = {};

  /// ID 迁移（旧 IP-ID → 新 MAC-ID）时回调，AppStore 用它把本地别名搬过去
  void Function(String oldId, String newId)? onIdMigrated;

  /// 改名指令：ESP-NOW 是广播，所以必须带 deviceId，只有匹配的模块才改。
  static const String cmdTopic = 'home/devices/cmd';
  // ★ 1.17.4：网关只把 cmd/ 开头的主题转成 ESP-NOW 广播。
  //   旧值 ir/living/uart_tx 只有 NAME| 改名会被网关读，OTA:* 指令根本不会
  //   用 ESP-NOW 发出去 → 设备收不到 → 表现为"唤不醒"。改走 cmd/broadcast。
  static const String legacyCmdTopic = 'cmd/broadcast';
  static const String scanPayload = 'DEV:SCAN';
  static const String pingPayload = 'OTA:PING';

  static String renamePayload(String id, String name) =>
      'NAME|$id|${name.trim()}';

  /// ★ 单台重启：带 |ID 的指令只有匹配的设备执行，其他设备不会跟着重启。
  static String targeted(String cmd, String id) {
    final s = id.trim();
    return s.isEmpty ? cmd : '$cmd|$s';
  }

  static String rebootFor(String id) => targeted('OTA:REBOOT', id);
  static String pingFor(String id) => targeted('OTA:PING', id);
  static String otaOnFor(String id) => targeted('OTA:ON', id);
  static String otaOffFor(String id) => targeted('OTA:OFF', id);

  /// MAC 规范化：AA:BB:CC:DD:EE:FF / aabbccddeeff / aa-bb-... 统一成大写冒号
  static String normMac(String raw) {
    final hex = raw.toUpperCase().replaceAll(RegExp(r'[^0-9A-F]'), '');
    if (hex.length != 12) return raw.trim().toUpperCase();
    return [
      for (int i = 0; i < 12; i += 2) hex.substring(i, i + 2)
    ].join(':');
  }

  bool _oldIpId(String id) => RegExp(r'^gw-\d{8,12}$').hasMatch(id);

  /// 旧固件的文本回报里没有 type 字段，只能按 ID 前缀推断
  /// （八键节点 kfb-、ESP-01 桥 esp01-、红外网关 gw-、MQTT 网关 broker-）
  static String typeForId(String id) {
    final s = id.trim().toLowerCase();
    if (s.startsWith('kfb-')) return 'key-node';
    if (s.startsWith('esp01-')) return 'esp01-bridge';
    if (s.startsWith('gw-')) return 'ir-gateway';
    if (s.startsWith('broker-')) return 'mqtt-broker';
    return '';
  }

  /// 返回 true 表示注册表有变化（需要刷新 UI）。
  bool ingest(String topic, String payload) {
    var s = payload.trim();
    if (s.startsWith('TXT:')) s = s.substring(4).trim();

    // ① 新版 JSON
    if (topic == 'home/devices/announce' || s.startsWith('DEV:')) {
      final raw = s.startsWith('DEV:') ? s.substring(4).trim() : s;
      try {
        final j = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final id = (j['id'] ?? '').toString().trim();
        if (id.isEmpty) return false;
        _touch(
          id,
          name: (j['name'] ?? '').toString(),
          type: (j['type'] ?? '').toString(),
          ver: (j['ver'] ?? '').toString(),
          ip: (j['ip'] ?? '').toString(),
          mac: (j['mac'] ?? '').toString(),
          mode: (j['mode'] ?? '').toString(),
        );
        return true;
      } catch (_) {
        return false;
      }
    }

    // ② ESP-01 文本回报（只有 id/ip，没有 MAC）
    if (s.startsWith('OTA:')) {
      final p = s.split(':');
      if (p.length >= 4) {
        final kind = p[1];
        if (kind == 'ANNOUNCE' ||
            kind == 'READY' ||
            kind == 'OFFLINE' ||
            kind == 'WIFIFAIL') {
          // ★ 4.5 起八键的心跳 READY 也带真实 IP。判定看 IP 而不是看报文名：
          //   有 IP = 确实在升级窗口里（能升级），没 IP 才是纯透传。
          final ipv = p[3].trim();
          final hasIp = ipv.isNotEmpty && ipv != '0.0.0.0';
          _touch(
            p[2],
            type: typeForId(p[2]),
            ip: ipv,
            ver: p.length >= 5 ? p[4] : '',
            mode: (kind == 'ANNOUNCE' || hasIp) ? 'ota' : 'transparent',
          );
          return true;
        }
        // 探活回应也能刷新在线时间（八键节点平时不连 WiFi，IP 是 0.0.0.0）
        if (kind == 'PONG') {
          _touch(p[2], type: typeForId(p[2]), mode: p.length >= 4 ? p[3] : '');
          return true;
        }
        if (kind == 'WIFICFG') {
          _touch(p[2], type: typeForId(p[2]), mode: 'transparent');
          return true;
        }
      }
    }

    // ③ 网关上线播报：文本里没有 ID，只有 IP。
    //    先看是不是已知设备（同 IP 就刷新那一台），避免再造一个 gw-<IP> 幽灵设备。
    if (topic == 'ir/living/status' && s.contains('online')) {
      final m = RegExp(r'IP=([0-9.]+)').firstMatch(s);
      if (m != null) {
        final ip = m.group(1)!;
        final known = devices.values.where((d) => d.ip == ip).toList();
        if (known.isNotEmpty) {
          _touch(known.first.id, ip: ip, mode: 'online');
        } else {
          _touch('gw-${ip.replaceAll('.', '')}',
              type: 'ir-gateway', ip: ip, mode: 'online');
        }
        return true;
      }
    }

    // ④ 四路继电器节点：独立设备（8266，MAC 尾 D42A），它只发 nodes/relay1/state，
    //   不发 DEV:/OTA:ANNOUNCE，所以以前被误挂到八键名下、设备管理页看不到它。
    //   现在单独登记一台 relay1，App 面板与设备管理都能看到真实在线状态。
    if (topic == 'nodes/relay1/state' || s.startsWith('nodes/relay1/state')) {
      _touch('relay1',
          name: '四路继电器',
          type: 'relay-node',
          mode: 'online',
          mac: '2C:3A:E8:3F:D4:2A');
      return true;
    }
    // ⑤ 八键节点按键心跳（没有 id，挂到已知的八键节点上）
    if (topic == 'ir/living/key' || s.startsWith('ir/living/key')) {
      final node = devices.values.where((d) => d.type == 'key-node');
      if (node.isNotEmpty) {
        _touch(node.first.id, type: 'key-node', mode: 'transparent');
      } else {
        _touch('kfb-8key', type: 'key-node', mode: 'transparent');
      }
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
    String mac = '',
    String mode = '',
  }) {
    final m = mac.isEmpty ? '' : normMac(mac);

    // 同一 MAC 已经以别的 ID 登记过 → 合并到新 ID（旧固件 gw-<IP> 升级后就是这条路径）
    if (m.isNotEmpty) {
      for (final old in devices.values.where((d) => d.mac == m && d.id != id).toList()) {
        _mergeInto(old, id);
      }
    }

    // 旧 IP 派生 ID：同 IP 的旧记录并到新记录上（迁移本地别名，不产生重复设备）
    // 只在旧记录没有 MAC 时合并，避免 DHCP 把同一 IP 分给另一台设备时张冠李戴
    if (ip.isNotEmpty) {
      final legacy = 'gw-${ip.replaceAll('.', '')}';
      final old = devices[legacy];
      if (legacy != id && old != null && _oldIpId(legacy) && old.mac.isEmpty) {
        _mergeInto(old, id);
      }

      final old8 = devices['kfb-8key'];
      if (old8 != null && id != 'kfb-8key' && id.startsWith('kfb-') && old8.mac.isEmpty) {
        _mergeInto(old8, id);
      }
    }

    final d = devices.putIfAbsent(id, () => KnownDevice(id: id));
    if (name.isNotEmpty) d.name = name;
    if (type.isNotEmpty) d.type = type;
    if (ver.isNotEmpty) d.ver = ver;
    // 0.0.0.0 表示当前没联网（ESP-01 纯透传），清掉旧 IP 免得显示一个打不开的升级链接
    if (ip.isNotEmpty) d.ip = (ip == '0.0.0.0' ? '' : ip);
    if (m.isNotEmpty) d.mac = m;
    if (mode.isNotEmpty) d.mode = mode;
    d.lastSeen = DateTime.now().millisecondsSinceEpoch;
  }

  /// 把 old 的名字/别名搬到 new，然后删掉 old
  void _mergeInto(KnownDevice old, String newId) {
    if (old.id == newId) return;
    final d = devices.putIfAbsent(newId, () => KnownDevice(id: newId));
    if (d.name.isEmpty) d.name = old.name;
    if (d.localName.isEmpty) d.localName = old.localName;
    if (d.type.isEmpty) d.type = old.type;
    if (d.ver.isEmpty) d.ver = old.ver;
    if (d.ip.isEmpty) d.ip = old.ip;
    if (d.mac.isEmpty) d.mac = old.mac;
    if (d.mode.isEmpty) d.mode = old.mode;
    d.lastSeen = DateTime.now().millisecondsSinceEpoch;
    devices.remove(old.id);
    if (old.localName.trim().isNotEmpty || old.name.trim().isNotEmpty) {
      onIdMigrated?.call(old.id, newId);
    }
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
