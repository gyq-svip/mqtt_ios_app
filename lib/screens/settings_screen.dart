import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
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
  String _probe = '';
  String _localIps = '';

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
  }

  @override
  void dispose() {
    for (final c in [_host, _port, _cid, _user, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadIps() async {
    try {
      final list = await NetworkInterface.list(
          type: InternetAddressType.IPv4, includeLoopback: false);
      final ips = list.expand((i) => i.addresses).map((a) => a.address).toList();
      if (mounted) setState(() => _localIps = ips.isEmpty ? '未取到' : ips.join('  '));
    } catch (e) {
      if (mounted) setState(() => _localIps = '读取失败：$e');
    }
  }

  /// 绕过 MQTT 协议，直接测 TCP 能不能通。
  /// 通 → 权限/网络没问题，问题在 MQTT 握手；不通 errno=1 → 本地网络权限。
  Future<void> _probeTcp(AppStore store) async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim()) ?? 1883;
    setState(() => _probe = '正在测试 $host:$port …');
    try {
      final s = await Socket.connect(host, port,
          timeout: const Duration(seconds: 5));
      s.destroy();
      setState(() => _probe = '✓ TCP 可达 $host:$port\n'
          '网络与本地网络权限都正常；若 MQTT 仍连不上，是协议/Broker 层的问题');
    } on SocketException catch (e) {
      final raw = '${e.message} errno=${e.osError?.errorCode ?? '?'}';
      setState(() => _probe = '✗ TCP 失败：$raw\n${store.friendlyError(raw)}');
    } catch (e) {
      setState(() => _probe = '✗ $e');
    }
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // ---- Broker ----
        _head('MQTT Broker'),
        TextField(
            controller: _host,
            decoration: const InputDecoration(
                labelText: '地址 (IP / 域名)', border: OutlineInputBorder(), isDense: true)),
        const SizedBox(height: 8),
        TextField(
            controller: _port,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: '端口', border: OutlineInputBorder(), isDense: true)),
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
            store.config.host = _host.text.trim();
            store.config.port = int.tryParse(_port.text.trim()) ?? 1883;
            store.config.clientId = _cid.text.trim();
            store.config.username = _user.text.trim();
            store.config.password = _pass.text.trim();
            store.save();
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已保存，点右上角重新连接生效')));
          },
          icon: const Icon(Icons.save, size: 17),
          label: const Text('保存并应用配置'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => _probeTcp(store),
          icon: const Icon(Icons.network_check, size: 17),
          label: const Text('测试 TCP 连通性（诊断用）'),
        ),
        if (_probe.isNotEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (_probe.startsWith('✓')
                      ? Colors.green
                      : Colors.orange)
                  .withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(_probe, style: const TextStyle(fontSize: 12)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('本机 IP：$_localIps',
              style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55))),
        ),

        // ---- 外观 ----
        _head('外观'),
        SwitchListTile(
          title: const Text('深色主题', style: TextStyle(fontSize: 13)),
          value: store.darkMode,
          dense: true,
          contentPadding: EdgeInsets.zero,
          onChanged: (v) => store.setDarkMode(v),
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
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withOpacity(0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('最近连接错误',
                    style: TextStyle(fontSize: 11, color: Colors.orange)),
                const SizedBox(height: 4),
                Text(store.lastError,
                    style: const TextStyle(fontSize: 12)),
                if (store.retryHint.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(store.retryHint,
                      style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ],
            ),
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
