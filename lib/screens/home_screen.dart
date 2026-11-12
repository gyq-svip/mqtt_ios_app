import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../version.dart';
import 'panel_screen.dart';
import 'debug_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  void _showConnectError(BuildContext context, AppStore store) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('连接失败原因'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(store.lastError, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 12),
              Text('当前 Broker：${store.config.host}:${store.config.port}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              if (store.retryHint.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(store.retryHint,
                    style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
              const SizedBox(height: 14),
              const Text(
                '排查顺序：\n'
                '1. 设置 → 隐私与安全性 → 本地网络 → 打开本 App\n'
                '2. 手机 WiFi 的 IP 应为 192.168.71.x（和网关同网段）\n'
                '3. 关掉 VPN / 无线局域网助理\n'
                '4. 改完权限杀掉 App 后台重开',
                style: TextStyle(fontSize: 12, height: 1.6),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              store.connect(manual: true);
            },
            child: const Text('立即重试'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.hub_outlined, size: 20, color: cs.primary),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MQTT 面板', style: TextStyle(fontSize: 16)),
                Text(kAppVersionText,
                    style: TextStyle(
                        fontSize: 9,
                        height: 1.1,
                        color: cs.onSurface.withOpacity(0.45))),
              ],
            ),
          ],
        ),
        bottom: (store.connected || store.lastError.isEmpty)
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(36),
                child: GestureDetector(
                  onTap: () => _showConnectError(context, store),
                  child: Container(
                    width: double.infinity,
                    color: Colors.orange.withOpacity(0.14),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            size: 14, color: Colors.orange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${store.lastError}  ${store.retryHint}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 10.5, color: Colors.orange),
                          ),
                        ),
                        const Text('详情',
                            style: TextStyle(
                                fontSize: 10, color: Colors.orange)),
                      ],
                    ),
                  ),
                ),
              ),
        actions: [
          // 连接状态胶囊
          GestureDetector(
            onTap: () => store.connected
                ? store.disconnect()
                : store.connect(manual: true),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: (store.connected ? Colors.green : Colors.orange)
                    .withOpacity(0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    store.connected ? Icons.wifi : Icons.wifi_off,
                    size: 13,
                    color: store.connected ? Colors.green : Colors.orange,
                  ),
                  const SizedBox(width: 5),
                  Text(store.status,
                      style: TextStyle(
                          fontSize: 11,
                          color: store.connected
                              ? Colors.green
                              : Colors.orange)),
                ],
              ),
            ),
          ),
          // 编辑模式开关（只在面板页显示）
          if (_tab == 0)
            IconButton(
              tooltip: store.editing ? '完成编辑' : '编辑布局',
              icon: Icon(
                  store.editing ? Icons.done : Icons.edit_outlined,
                  size: 20,
                  color: store.editing ? cs.primary : null),
              onPressed: () => store.setEditing(!store.editing),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _tab,
        children: const [
          PanelScreen(),
          DebugScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: '面板'),
          NavigationDestination(
              icon: Icon(Icons.terminal_outlined),
              selectedIcon: Icon(Icons.terminal),
              label: '调试'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: '设置'),
        ],
      ),
    );
  }
}
