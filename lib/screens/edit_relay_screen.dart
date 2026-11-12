import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';

class EditRelayScreen extends StatefulWidget {
  final RelayDevice? relay;
  const EditRelayScreen(this.relay, {super.key});

  @override
  State<EditRelayScreen> createState() => _EditRelayScreenState();
}

class _EditRelayScreenState extends State<EditRelayScreen> {
  late TextEditingController _id;
  late TextEditingController _name;

  @override
  void initState() {
    super.initState();
    _id = TextEditingController(text: widget.relay?.id ?? '');
    _name = TextEditingController(text: widget.relay?.name ?? '');
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.relay == null ? '添加设备' : '编辑设备')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
                controller: _id,
                decoration:
                    const InputDecoration(labelText: '设备 ID（如 relay1）')),
            TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: '显示名称')),
            const SizedBox(height: 16),
            const Text(
                '保存后 APP 订阅 nodes/<ID>/state 显示开关；控制命令发到 cmd/<ID>。'
                '多块继电器改 ID 为 relay2 / relay3… 即可。',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const Spacer(),
            ElevatedButton(
              onPressed: () {
                final id = _id.text.trim();
                if (id.isEmpty) return;
                if (widget.relay == null) {
                  store.relays
                      .add(RelayDevice(id: id, name: _name.text.trim()));
                  if (store.connected) store.subscribeTopic('nodes/$id/state');
                } else {
                  widget.relay!.id = id;
                  widget.relay!.name = _name.text.trim();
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
