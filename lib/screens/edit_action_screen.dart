import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';

class EditActionScreen extends StatefulWidget {
  final CustomAction? a;
  const EditActionScreen(this.a, {super.key});

  @override
  State<EditActionScreen> createState() => _EditActionScreenState();
}

class _EditActionScreenState extends State<EditActionScreen> {
  late TextEditingController _label;
  late TextEditingController _topic;
  late TextEditingController _payload;
  int _qos = 0;
  bool _retain = false;

  @override
  void initState() {
    super.initState();
    _label = TextEditingController(text: widget.a?.label ?? '');
    _topic = TextEditingController(text: widget.a?.topic ?? '');
    _payload = TextEditingController(text: widget.a?.payload ?? '');
    _qos = widget.a?.qos ?? 0;
    _retain = widget.a?.retain ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      appBar:
          AppBar(title: Text(widget.a == null ? '添加按钮' : '编辑按钮')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
                controller: _label,
                decoration:
                    const InputDecoration(labelText: '按钮文字 (如 打开客厅灯)')),
            TextField(
                controller: _topic,
                decoration:
                    const InputDecoration(labelText: 'MQTT 主题 (如 cmd/relay1)')),
            TextField(
                controller: _payload,
                decoration:
                    const InputDecoration(labelText: '发送内容 (如 JDQaon)')),
            const SizedBox(height: 10),
            DropdownButtonFormField<int>(
              value: _qos,
              items: const [
                DropdownMenuItem(value: 0, child: Text('QoS 0')),
                DropdownMenuItem(value: 1, child: Text('QoS 1')),
                DropdownMenuItem(value: 2, child: Text('QoS 2')),
              ],
              onChanged: (v) => setState(() => _qos = v ?? 0),
            ),
            SwitchListTile(
              title: const Text('Retain (保留最后一条消息)'),
              value: _retain,
              onChanged: (v) => setState(() => _retain = v),
            ),
            const SizedBox(height: 16),
            const Text(
                '这就是你想要的“自定义按钮”：点一下就把指定主题+参数发出去。'
                '可用来控红外、场景、任意设备。',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const Spacer(),
            ElevatedButton(
              onPressed: () {
                final topic = _topic.text.trim();
                if (topic.isEmpty) return;
                if (widget.a == null) {
                  store.actions.add(CustomAction(
                    label: _label.text.trim(),
                    topic: topic,
                    payload: _payload.text.trim(),
                    qos: _qos,
                    retain: _retain,
                  ));
                } else {
                  widget.a!.label = _label.text.trim();
                  widget.a!.topic = topic;
                  widget.a!.payload = _payload.text.trim();
                  widget.a!.qos = _qos;
                  widget.a!.retain = _retain;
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
