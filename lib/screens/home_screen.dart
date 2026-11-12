import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import 'relay_screen.dart';
import 'sensors_screen.dart';
import 'custom_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  final List<Widget> _pages = const [
    RelayScreen(),
    SensorsScreen(),
    CustomScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('MQTT 控制台'),
        actions: [
          Row(
            children: [
              Icon(store.connected ? Icons.wifi : Icons.wifi_off, size: 16),
              const SizedBox(width: 4),
              Text(store.status, style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () =>
                    store.connected ? store.disconnect() : store.connect(),
                child: Text(
                  store.connected ? '断开' : '连接',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
      body: _pages[_tab],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tab,
        onTap: (i) => setState(() => _tab = i),
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.power), label: '设备'),
          BottomNavigationBarItem(
              icon: Icon(Icons.thermostat), label: '传感器'),
          BottomNavigationBarItem(
              icon: Icon(Icons.touch_app), label: '自定义'),
          BottomNavigationBarItem(
              icon: Icon(Icons.settings), label: '设置'),
        ],
      ),
    );
  }
}
