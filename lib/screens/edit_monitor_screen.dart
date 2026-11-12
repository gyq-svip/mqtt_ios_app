import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';

class EditMonitorScreen extends StatefulWidget {
  final MonitorItem? m;
  const EditMonitorScreen(this.m, {super.key});

  @override
  State<EditMonitorScreen> createState() => _EditMonitorScreenState();
}

class _EditMonitorScreenState extends State<EditMonitorScreen> {
  late TextEditingController _name;
  late TextEditingController _topic;
  late TextEditingController _unit;
  late TextEditingController _path;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.m?.name ?? '');
    _topic = TextEditingController(text: widget.m?.topic ?? '');
    _unit = TextEditingController(text: widget.m?.unit ?? '');
    _path = TextEditingController(text: widget.m?.jsonPath ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.m == null ? '添加传感器' : '编辑传感器')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: '显示名称')),
            TextField(
                controller: _topic,
                decoration: const InputDecoration(
                    labelText: 'MQTT 主题 (如 sensors/dht22/temperature)')),
            TextField(
                controller: _unit,
                decoration:
                    const InputDecoration(labelText: '单位 (如 °C, %, 可选)')),
            TextField(
                controller: _path,
                decoration: const InputDecoration(
                    labelText: 'JSON 取值路径 (可选, 如 temp；留空显示原始)')),
            const SizedBox(height: 16),
            const Text(
                '示例: 主题 sensors/dht22/state, 内容 {"temp":25.3,"humi":60}，'
                '填 "temp" 即只显示 25.3。',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const Spacer(),
            ElevatedButton(
              onPressed: () {
                final topic = _topic.text.trim();
                if (topic.isEmpty) return;
                if (widget.m == null) {
                  store.monitors.add(MonitorItem(
                    name: _name.text.trim(),
                    topic: topic,
                    unit: _unit.text.trim(),
                    jsonPath: _path.text.trim(),
                  ));
                  if (store.connected) store.subscribeTopic(topic);
                } else {
                  widget.m!.name = _name.text.trim();
                  widget.m!.topic = topic;
                  widget.m!.unit = _unit.text.trim();
                  widget.m!.jsonPath = _path.text.trim();
                }
                store.save();
                Navigator.pop(context);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}
