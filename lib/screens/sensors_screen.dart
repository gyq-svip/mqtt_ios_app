import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import 'edit_monitor_screen.dart';

class SensorsScreen extends StatelessWidget {
  const SensorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final m in store.monitors) _MonitorCard(m),
          if (store.monitors.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('还没有传感器，点右下角 + 添加（如 sensors/dht22/temperature）',
                  style: TextStyle(color: Colors.grey)),
            ),
          const SizedBox(height: 60),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EditMonitorScreen(null)),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _MonitorCard extends StatelessWidget {
  final MonitorItem m;
  const _MonitorCard(this.m);

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final raw = store.latest[m.topic] ?? '—';
    final val = extractMonitorValue(m, raw);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    m.name.isEmpty ? m.topic : m.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 18),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => EditMonitorScreen(m)),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                  onPressed: () {
                    store.monitors.remove(m);
                    store.save();
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('$val${m.unit}',
                style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: Colors.teal)),
            const SizedBox(height: 4),
            Text(
                '主题: ${m.topic}${m.jsonPath.isNotEmpty ? '  (提取: ${m.jsonPath})' : ''}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            if (m.jsonPath.isNotEmpty)
              Text('原始: $raw',
                  style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
