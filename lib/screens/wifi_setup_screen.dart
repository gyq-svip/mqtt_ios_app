// 一键配网：把家里 WiFi 的 SSID/密码发给所有 ESP-NOW 节点。
// 走 cmd/broadcast → 网关转 ESP-NOW 广播 → 各节点存 EEPROM + 重启验证。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../device_registry.dart';

class WifiSetupScreen extends StatefulWidget {
  const WifiSetupScreen({super.key});

  @override
  State<WifiSetupScreen> createState() => _WifiSetupScreenState();
}

class _WifiSetupScreenState extends State<WifiSetupScreen> {
  final _ssid = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _sending = false;
  String _result = '';

  @override
  void dispose() {
    _ssid.dispose();
    _pass.dispose();
    super.dispose();
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s), duration: const Duration(seconds: 2)));
  }

  Future<void> _send() async {
    final ssid = _ssid.text.trim();
    final pass = _pass.text;
    if (ssid.isEmpty) {
      _toast('先填 WiFi 名称（SSID）');
      return;
    }
    if (ssid.contains('|') || pass.contains('|')) {
      _toast('SSID 和密码都不能含 | 字符');
      return;
    }
    if (ssid.length > 32 || pass.length > 64) {
      _toast('SSID≤32 字符、密码≤64 字符');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('确认改所有设备的 WiFi？'),
        content: Text(
          '将把「$ssid」的账号密码发给所有在线的 ESP-NOW 节点。\n\n'
          '每台会存进 EEPROM、自动重启验证。约 10~20 秒后回报结果。\n\n'
          '⚠ 密码是明文广播，只在自家局域网用；家里若有无关的 ESP 设备也会收到。',
          style: const TextStyle(height: 1.5),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('确认发送')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final store = Provider.of<AppStore>(context, listen: false);
    final payload = 'WIFI|$ssid|$pass';
    setState(() {
      _sending = true;
      _result = '发送中…';
    });

    // 连发 3 次防 ESP-NOW 广播丢包；只发 cmd/broadcast（网关唯一转 ESP-NOW 的通道）
    for (int i = 0; i < 3; i++) {
      store.publish(DeviceRegistry.legacyCmdTopic, payload,
          kind: '配网', op: '改所有设备 WiFi ($ssid)');
      await Future.delayed(const Duration(milliseconds: 250));
    }
    // 触发一次扫描，让节点回报 WIFISAVED / WIFIFAIL
    store.publish(DeviceRegistry.legacyCmdTopic, 'WIFI?', kind: '配网', op: '查配网结果');

    if (!mounted) return;
    setState(() {
      _sending = false;
      _result = '已发送 WIFI|$ssid|•••••• ×3\n'
          '设备会自动重启验证，约 10~20 秒后在日志里看 OTA:WIFISAVED / WIFIFAIL。\n'
          '可用下方按钮查询当前各设备连的 WiFi。';
    });
  }

  void _query() {
    final store = Provider.of<AppStore>(context, listen: false);
    store.publish(DeviceRegistry.legacyCmdTopic, 'WIFI?', kind: '配网', op: '查 WiFi 配置');
    _toast('已发 WIFI?，看日志里的 OTA:WIFICFG');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('一键配 WiFi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('把所有 ESP-NOW 设备改到同一个 WiFi',
                      style: TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600, color: cs.primary)),
                  const SizedBox(height: 4),
                  Text('网关/红外/八键/ESP-01/继电器/温度节点 一起改，不用一台台来。',
                      style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.65))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ssid,
            decoration: const InputDecoration(
              labelText: 'WiFi 名称 (SSID)',
              prefixIcon: Icon(Icons.wifi),
              border: OutlineInputBorder(),
            ),
            autocorrect: false,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pass,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: 'WiFi 密码',
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.wifi_tethering),
                  label: Text(_sending ? '发送中…' : '一键改全部'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _query,
                icon: const Icon(Icons.query_stats),
                label: const Text('查询'),
              ),
            ],
          ),
          if (_result.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              color: cs.primaryContainer.withOpacity(0.35),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: SelectableText(_result,
                    style: const TextStyle(fontSize: 12, height: 1.5)),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('说明', style: TextStyle(fontWeight: FontWeight.w600, color: cs.primary)),
                  const SizedBox(height: 6),
                  _tip('发送主题：cmd/broadcast（网关转 ESP-NOW 广播）'),
                  _tip('指令格式：WIFI|SSID|密码，连发 3 次防丢包'),
                  _tip('SSID≤32、密码≤64、都不能含 |；密码明文，仅自家局域网用'),
                  _tip('节点收到后存 EEPROM、重启验证；连上回 WIFISAVED，失败回 WIFIFAIL'),
                  _tip('改的是节点「升级时连 WiFi」的凭据，平时仍是纯 ESP-NOW 不联网'),
                  _tip('查询用 WIFI?，回 OTA:WIFICFG:<id>:<ssid>:connected（不回传密码）'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tip(String s) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('· ', style: TextStyle(fontSize: 12)),
            Expanded(
                child: Text(s,
                    style: TextStyle(fontSize: 11.5, height: 1.5, color: hintColor))),
          ],
        ),
      );

  Color get hintColor => Theme.of(context).colorScheme.onSurface.withOpacity(0.7);
}
