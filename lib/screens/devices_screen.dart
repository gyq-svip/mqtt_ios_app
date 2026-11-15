// 设备管理页：在线模块列表 + 改名 + 扫描 + ESP-01 快捷唤醒。
// 名字优先显示 App 本地别名（立即生效），同时把 NAME|<id>|<名字> 发给模块，
// 模块端支持改名后会自己持久化并在上报里带上名字。
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../device_registry.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final store = Provider.of<AppStore>(context, listen: false);
      store.ensureDeviceSubscriptions();
      store.scanDevices();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _rename(BuildContext context, AppStore store, KnownDevice d) {
    final ctrl = TextEditingController(text: d.displayName);
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('给模块起个名字'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('设备 ID：${d.id}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              maxLength: 24,
              decoration: const InputDecoration(
                hintText: '例如：客厅透传 / 红外网关 / 八键面板',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '本地别名立刻生效；同时会发一条改名指令给模块，\n模块端支持后重启也不会丢。',
              style: TextStyle(fontSize: 10.5, height: 1.5, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存')),
        ],
      ),
    ).then((ok) {
      if (ok == true) {
        final name = ctrl.text.trim();
        if (name.isNotEmpty) store.renameDevice(d.id, name);
      }
      ctrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    final list = store.deviceRegistry.sorted;

    return Scaffold(
      appBar: AppBar(
        title: const Text('设备管理'),
        actions: [
          IconButton(
            tooltip: '扫描在线模块',
            icon: const Icon(Icons.refresh, size: 20),
            onPressed: () {
              store.ensureDeviceSubscriptions();
              store.scanDevices();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('已发扫描指令，等模块回报…'),
                  duration: Duration(seconds: 1)));
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            color: cs.primary.withOpacity(0.07),
            child: Text(
              '在线 ${list.where((d) => d.online).length} 台 / 共 ${list.length} 台'
              '  ·  点名字可改名，点指令可复制',
              style: TextStyle(fontSize: 11.5, color: cs.onSurface.withOpacity(0.75)),
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.hub_outlined,
                              size: 44, color: cs.onSurface.withOpacity(0.25)),
                          const SizedBox(height: 12),
                          const Text('还没发现模块',
                              style: TextStyle(fontSize: 14)),
                          const SizedBox(height: 8),
                          Text(
                            '确认已连上 Broker，点右上刷新发扫描指令。\n'
                            'ESP-01 平时不联网，发 OTA:PING 或 OTA:REBOOT 才会回报；\n'
                            '天问状态心跳、网关上线播报也会自动登记。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 11.5,
                                height: 1.6,
                                color: cs.onSurface.withOpacity(0.6)),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: list.length,
                    itemBuilder: (ctx, i) => _card(context, store, list[i], cs),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _card(
      BuildContext context, AppStore store, KnownDevice d, ColorScheme cs) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  d.online ? Icons.circle : Icons.circle_outlined,
                  size: 9,
                  color: d.online ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: InkWell(
                    onTap: () => _rename(context, store, d),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(d.displayName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 5),
                        Icon(Icons.edit_outlined,
                            size: 13, color: cs.onSurface.withOpacity(0.4)),
                      ],
                    ),
                  ),
                ),
                Text(d.ago,
                    style: TextStyle(
                        fontSize: 10.5, color: cs.onSurface.withOpacity(0.5))),
              ],
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                _chip(cs, d.typeLabel),
                _chip(cs, d.modeLabel),
                if (d.ver.isNotEmpty) _chip(cs, d.ver),
              ],
            ),
            const SizedBox(height: 6),
            Text('ID  ${d.id}',
                style: TextStyle(
                    fontSize: 10.5,
                    fontFamily: 'monospace',
                    color: cs.onSurface.withOpacity(0.6))),
            if (d.ip.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('IP  ${d.ip}   →   http://${d.ip}/ir',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontFamily: 'monospace',
                        color: cs.primary.withOpacity(0.9))),
              ),
            if (d.type == 'esp01-bridge' || d.id.startsWith('esp01-'))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    _action(context, store, '唤醒升级',
                        DeviceRegistry.legacyCmdTopic, 'OTA:REBOOT'),
                    const SizedBox(width: 8),
                    _action(context, store, '探活',
                        DeviceRegistry.legacyCmdTopic, 'OTA:PING'),
                    const SizedBox(width: 8),
                    _action(context, store, '退回透传',
                        DeviceRegistry.legacyCmdTopic, 'OTA:OFF'),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _chip(ColorScheme cs, String s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: cs.primary.withOpacity(0.09),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(s,
            style: TextStyle(fontSize: 10, color: cs.primary.withOpacity(0.95))),
      );

  Widget _action(BuildContext context, AppStore store, String label,
      String topic, String payload) {
    return Expanded(
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 4),
          minimumSize: const Size(0, 30),
          textStyle: const TextStyle(fontSize: 10.5),
        ),
        onPressed: () {
          for (int i = 0; i < 3; i++) {
            Future.delayed(Duration(milliseconds: i * 150), () {
              store.publish(topic, payload);
            });
          }
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('已发 $payload ×3'),
              duration: const Duration(seconds: 1)));
        },
        child: Text(label),
      ),
    );
  }
}
