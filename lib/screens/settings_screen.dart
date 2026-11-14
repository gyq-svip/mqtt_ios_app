import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../bg_service.dart';
import '../models.dart';
import '../net_diag.dart';
import '../net_permission.dart';
import '../version.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _host;
  late TextEditingController _port;
  late TextEditingController _cid;
  late TextEditingController _user;
  late TextEditingController _pass;
  late TextEditingController _wsPath;

  String _probe = '';
  String _scanMsg = '';
  String _publicMsg = '';
  String _permMsg = '';
  bool _permOk = false;
  List<ScanHit> _scanHits = [];
  bool _busy = false;
  String _localIps = '';

  /// 主动申请网络权限：先发一次公网请求，再探一次局域网 broker。
  /// 这两步会触发 iOS 的「本地网络 / 无线局域网」授权弹窗。
  Future<void> _primeNet(AppStore store) async {
    setState(() {
      _busy = true;
      _permMsg = '正在申请网络权限…如果弹出「允许访问本地网络」，请点允许';
    });
    final r = await NetPermission.prime(
      host: store.config.host,
      port: store.config.port,
    );
    store.markNetworkPrimed();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _permOk = r.lan;
      _permMsg = '${r.summary}\n\n${r.log}';
    });
  }

  @override
  void initState() {
    super.initState();
    _loadIps();
    final c = Provider.of<AppStore>(context, listen: false).config;
    _host = TextEditingController(text: c.host);
    _port = TextEditingController(text: c.port.toString());
    _cid = TextEditingController(text: c.clientId);
    _user = TextEditingController(text: c.username);
    _pass = TextEditingController(text: c.password);
    _wsPath = TextEditingController(text: c.wsPath);
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _cid, _user, _pass, _wsPath]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadIps() async {
    try {
      final ips = await NetDiag.localIps();
      if (mounted) {
        setState(() => _localIps = ips.isEmpty ? '未取到（没连 WiFi？）' : ips.join('  '));
      }
    } catch (e) {
      if (mounted) setState(() => _localIps = '读取失败：$e');
    }
  }

  int get _portValue => int.tryParse(_port.text.trim()) ?? 1883;

  /// 切换传输方式：端口若是旧方式默认值就跟着换，避免用户手动改
  void _setTransport(AppStore store, MqttTransport t) {
    if (store.config.transport == t) return;
    final oldDefault = defaultPortFor(store.config.transport);
    if (int.tryParse(_port.text.trim()) == oldDefault) {
      _port.text = defaultPortFor(t).toString();
    }
    setState(() {
      store.config.transport = t;
      store.config.port = _portValue;
    });
    store.save();
  }

  void _applyToStore(AppStore store) {
    store.config.host = _host.text.trim();
    store.config.port = _portValue;
    store.config.clientId = _cid.text.trim();
    store.config.username = _user.text.trim();
    store.config.password = _pass.text.trim();
    store.config.wsPath = _wsPath.text.trim().isEmpty ? '/mqtt' : _wsPath.text.trim();
    store.save();
  }

  /// 绕过 MQTT 协议，直接测 TCP 能不能通
  Future<void> _probeTcp(AppStore store) async {
    setState(() => _probe = '正在测试 ${_host.text.trim()}:$_portValue …');
    final r = await NetDiag.tcpProbe(_host.text.trim(), _portValue);
    if (!mounted) return;
    setState(() {
      _probe = r.ok
          ? '${r.text}\n网络与本地网络权限都正常；若 MQTT 仍连不上，'
              '就是协议/Broker 层的问题（端口对但服务不是 MQTT）'
          : '${r.text}\n${store.friendlyError(r.text)}';
    });
  }

  /// 扫一遍 /24 网段，找开放 MQTT 端口的设备（顺带验证本地网络权限）
  Future<void> _scanLan() async {
    final ports = <int>{1883, _portValue};
    setState(() {
      _busy = true;
      _scanMsg = '正在扫描局域网（/24 网段，端口 ${ports.join('/')}）…';
      _scanHits = [];
    });
    final r = await NetDiag.scanSubnet(ports: ports);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _scanHits = r.hits;
      _scanMsg = r.summary;
    });
  }

  /// 连一次公网 broker：证明 App 的 MQTT 实现没问题
  Future<void> _testPublic() async {
    setState(() {
      _busy = true;
      _publicMsg = '正在连接公网 broker.emqx.io:1883 …';
    });
    final r = await NetDiag.publicBrokerTest();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _publicMsg = r.text;
    });
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary)),
      );

  Widget _resultBox(String text, {bool? ok}) {
    final color = ok == null
        ? Colors.blueGrey
        : ok
            ? Colors.green
            : Colors.orange;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, height: 1.5)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // ---- Broker ----
        _head('MQTT Broker'),
        TextField(
            controller: _host,
            decoration: const InputDecoration(
                labelText: '地址 (IP / 域名)',
                border: OutlineInputBorder(),
                isDense: true)),
        const SizedBox(height: 8),
        TextField(
            controller: _port,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: '端口', border: OutlineInputBorder(), isDense: true)),
        const SizedBox(height: 10),
        Text('传输方式',
            style: TextStyle(fontSize: 11, color: cs.onSurface.withOpacity(0.6))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: MqttTransport.values.map((t) {
            final sel = store.config.transport == t;
            return ChoiceChip(
              label: Text(
                '${mqttTransportLabel(t)}（${defaultPortFor(t)}）',
                style: const TextStyle(fontSize: 11),
              ),
              selected: sel,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => _setTransport(store, t),
            );
          }).toList(),
        ),
        const SizedBox(height: 6),
        Text(
          store.config.transport == MqttTransport.tcp
              ? 'TCP 最省事，但 iOS 访问 192.168.x.x 必须拿到「本地网络」授权；'
                  '拿不到就换 WebSocket + 公网 broker。'
              : 'WebSocket 走 HTTP 升级，配合公网 broker / 域名时不需要本地网络授权；'
                  'EMQX 默认路径 /mqtt，mosquitto 常见 /mqtt 或 /ws。',
          style: TextStyle(fontSize: 10.5, color: cs.onSurface.withOpacity(0.5), height: 1.4),
        ),
        if (store.config.transport != MqttTransport.tcp) ...[
          const SizedBox(height: 8),
          TextField(
              controller: _wsPath,
              decoration: const InputDecoration(
                  labelText: 'WebSocket 路径',
                  hintText: '/mqtt',
                  border: OutlineInputBorder(),
                  isDense: true)),
        ],
        const SizedBox(height: 8),
        TextField(
            controller: _cid,
            decoration: const InputDecoration(
                labelText: 'Client ID (留空自动)',
                border: OutlineInputBorder(),
                isDense: true)),
        const SizedBox(height: 8),
        TextField(
            controller: _user,
            decoration: const InputDecoration(
                labelText: '用户名 (NAS 认证用，局域网可空)',
                border: OutlineInputBorder(),
                isDense: true)),
        const SizedBox(height: 8),
        TextField(
            controller: _pass,
            obscureText: true,
            decoration: const InputDecoration(
                labelText: '密码', border: OutlineInputBorder(), isDense: true)),
        const SizedBox(height: 10),
        SwitchListTile(
          title: const Text('启动自动连接', style: TextStyle(fontSize: 13)),
          value: store.config.autoConnect,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => store.setAutoConnect(v),
        ),
        FilledButton.icon(
          onPressed: () {
            _applyToStore(store);
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已保存，点右上角重新连接生效')));
          },
          icon: const Icon(Icons.save, size: 17),
          label: const Text('保存并应用配置'),
        ),

        // ---- 网络权限 ----
        _head('网络权限'),
        Text(
          'iOS 装完必须先给「本地网络」授权，否则点多少次连接都会失败。'
          '点下面的按钮，App 会主动发一次网络请求把系统弹窗拉起来。',
          style: TextStyle(
              fontSize: 10.5, height: 1.5, color: cs.onSurface.withOpacity(0.55)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _primeNet(store),
          icon: const Icon(Icons.shield_outlined, size: 17),
          label: const Text('主动申请网络权限（首次必做）'),
        ),
        if (_permMsg.isNotEmpty) _resultBox(_permMsg, ok: _permOk),

        // ---- 连接诊断 ----
        _head('连接诊断'),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: cs.primary.withOpacity(0.06),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.my_location, size: 13, color: cs.primary),
                  const SizedBox(width: 5),
                  const Text('本机 IP：', style: TextStyle(fontSize: 11)),
                  Expanded(
                    child: Text(_localIps,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: cs.primary)),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    icon: const Icon(Icons.refresh, size: 14),
                    onPressed: _loadIps,
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text('连接的 Broker：${store.config.endpoint}',
                  style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _probeTcp(store),
          icon: const Icon(Icons.network_check, size: 17),
          label: const Text('测试 TCP 连通性'),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: _busy ? null : _scanLan,
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.radar, size: 17),
          label: const Text('扫描局域网 Broker'),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: _busy ? null : _testPublic,
          icon: const Icon(Icons.public, size: 17),
          label: const Text('测试公网 Broker'),
        ),
        if (_probe.isNotEmpty)
          _resultBox(_probe, ok: _probe.startsWith('✓')),
        if (_scanMsg.isNotEmpty)
          _resultBox(_scanMsg, ok: _scanHits.isNotEmpty),
        if (_scanHits.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _scanHits
                  .map((hit) => ActionChip(
                        label: Text('用 ${hit.label}',
                            style: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          setState(() {
                            _host.text = hit.ip;
                            _port.text = '${hit.port}';
                            // 1883 走 TCP，其它端口大概率是 WebSocket
                            store.config.transport = hit.port == 1883
                                ? MqttTransport.tcp
                                : store.config.transport;
                          });
                          _applyToStore(store);
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('已填入该地址，点右上角连接')));
                        },
                      ))
                  .toList(),
            ),
          ),
        if (_publicMsg.isNotEmpty)
          _resultBox(_publicMsg, ok: _publicMsg.startsWith('✓')),

        // ---- 后台运行 ----
        _head('后台运行'),
        SwitchListTile(
          title: const Text('后台常驻', style: TextStyle(fontSize: 13)),
          subtitle: Text(
            BackgroundService.supported
                ? 'Android：开启前台服务后，锁屏 / 切后台也不会掉线（会有常驻通知，稍微费电）'
                : 'iOS 不允许长连接常驻后台：锁屏一会会断，回到前台自动重连（这版已支持自动重连）',
            style: const TextStyle(fontSize: 10, height: 1.45),
          ),
          value: store.keepAlive,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) async {
            final ok = await BackgroundService.setEnabled(v);
            store.setKeepAlive(v);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(v
                  ? (ok || !BackgroundService.supported
                      ? '已开启后台常驻'
                      : '开启失败：系统拒绝了前台服务（部分机型需要允许通知）')
                  : '已关闭后台常驻'),
            ));
          },
        ),

        // ---- 数据清理 ----
        _head('数据清理'),
        const Text('日志（最多保留 300 条）', style: TextStyle(fontSize: 11)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final e in const [
              ('2 小时前', Duration(hours: 2)),
              ('24 小时前', Duration(hours: 24)),
              ('7 天前', Duration(days: 7)),
            ])
              ActionChip(
                label: Text('清除${e.$1}', style: const TextStyle(fontSize: 10)),
                onPressed: () {
                  store.clearLogsBefore(e.$2);
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已清除${e.$1}的日志')));
                },
              ),
            ActionChip(
              label: const Text('全部清空', style: TextStyle(fontSize: 10)),
              onPressed: () => store.clearLogs(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('曲线历史', style: TextStyle(fontSize: 11)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final e in const [
              ('2 小时前', Duration(hours: 2)),
              ('24 小时前', Duration(hours: 24)),
              ('7 天前', Duration(days: 7)),
            ])
              ActionChip(
                label:
                    Text('清除${e.$1}数据', style: const TextStyle(fontSize: 10)),
                onPressed: () {
                  store.clearHistoryBefore(e.$2);
                  ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('已清除${e.$1}的曲线数据')));
                },
              ),
            ActionChip(
              label: const Text('全部清空', style: TextStyle(fontSize: 10)),
              onPressed: () => store.clearHistory(),
            ),
          ],
        ),

        // ---- 外观 ----
        _head('外观'),
        // 字号：日志/面板/按钮统一缩放，解决"字太小看不清"
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(
            children: [
              const Text('字号', style: TextStyle(fontSize: 13)),
              const SizedBox(width: 10),
              Text(
                _scaleLabel(store.uiScale),
                style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Wrap(
            spacing: 8,
            children: [
              for (final s in const [1.0, 1.15, 1.3, 1.45])
                ChoiceChip(
                  label: Text(_scaleLabel(s),
                      style: const TextStyle(fontSize: 11)),
                  selected: (store.uiScale - s).abs() < 0.01,
                  onSelected: (_) => store.setUiScale(s),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('调大后日志、设置、面板文字会一起变大（面板控件按比例缩放，布局不变）',
              style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55))),
        ),
        SwitchListTile(
          title: const Text('深色主题', style: TextStyle(fontSize: 13)),
          value: store.darkMode,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => store.setDarkMode(v),
        ),
        SwitchListTile(
          title: const Text('点控件时震动反馈', style: TextStyle(fontSize: 13)),
          subtitle: const Text('开关 / 按键 / 方向键 / 滑杆松手都会轻震一下',
              style: TextStyle(fontSize: 10)),
          value: store.haptics,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => store.setHaptics(v),
        ),
        SwitchListTile(
          title: const Text('左右滑动切换页面', style: TextStyle(fontSize: 13)),
          subtitle: const Text('在面板空白处横滑换页（滑杆、摇杆不受影响）',
              style: TextStyle(fontSize: 10)),
          value: store.swipePages,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => store.setSwipePages(v),
        ),

        // ---- 面板管理 ----
        _head('面板管理'),
        ListTile(
          leading: const Icon(Icons.refresh, size: 20),
          title: const Text('恢复默认面板'),
          subtitle: const Text('用当前网关的示例控件替换整个面板',
              style: TextStyle(fontSize: 11)),
          contentPadding: EdgeInsets.zero,
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('恢复默认面板？'),
                content: const Text('当前所有自定义控件会被替换，建议先导出备份。'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('确定')),
                ],
              ),
            );
            if (ok == true) await store.resetToDefault();
          },
        ),
        ListTile(
          leading: const Icon(Icons.clear_all, size: 20),
          title: const Text('清空曲线历史'),
          subtitle: const Text('只清数据点，不动控件', style: TextStyle(fontSize: 11)),
          contentPadding: EdgeInsets.zero,
          onTap: () => store.clearHistory(),
        ),

        // ---- 导入导出 ----
        _head('导入 / 导出（面板 + 全部参数）'),
        const Text('复制备份或发给别人；粘贴他人配置后点导入可一键恢复。',
            style: TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final data = await store.exportJson();
                  if (!context.mounted) return;
                  await Clipboard.setData(ClipboardData(text: data));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('配置已复制到剪贴板')));
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('导出'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData(Clipboard.kTextPlain);
                  if (data?.text != null) {
                    final ok = await store.importJson(data!.text!);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content:
                            Text(ok ? '导入成功' : '导入失败，格式错误')));
                  }
                },
                icon: const Icon(Icons.paste, size: 16),
                label: const Text('导入'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => store.connected
              ? store.disconnect()
              : store.connect(manual: true),
          icon: Icon(store.connected ? Icons.link_off : Icons.link, size: 17),
          label: Text(store.connected ? '断开连接' : '立即连接'),
        ),
        if (!store.connected && store.lastError.isNotEmpty)
          _resultBox(
            '最近连接错误（${store.config.endpoint}）\n${store.lastError}'
            '${store.lastRawError.isEmpty ? '' : '\n\n原始错误：${store.lastRawError}'}'
            '${store.retryHint.isEmpty ? '' : '\n\n${store.retryHint}'}',
            ok: false,
          ),
        const SizedBox(height: 30),

        // ---- 关于 / 版本 ----
        _head('关于'),
        ListTile(
          leading: const Icon(Icons.info_outline, size: 20),
          title: const Text('MQTT 面板 $kAppVersionText'),
          subtitle: const Text('ESP32 网关 · 多页面自定义面板',
              style: TextStyle(fontSize: 11)),
          contentPadding: EdgeInsets.zero,
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(kAppVersion,
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary)),
          ),
        ),
        const SizedBox(height: 30),
      ],
    );
  }
}

/// 字号档位的中文名
String _scaleLabel(double s) {
  if (s < 1.05) return '标准';
  if (s < 1.25) return '大';
  if (s < 1.38) return '很大';
  return '特大';
}
