import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import 'edit_action_screen.dart';

class CustomScreen extends StatelessWidget {
  const CustomScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final a in store.actions) _ActionTile(a),
          if (store.actions.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('还没有自定义按钮，点右下角 + 添加。'
                  '这就是“发送指定参数”的按钮：点一下把指定主题+内容发出去。',
                  style: TextStyle(color: Colors.grey)),
            ),
          const SizedBox(height: 60),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EditActionScreen(null)),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final CustomAction a;
  const _ActionTile(this.a);

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: ListTile(
                title: Text(a.label.isEmpty ? a.topic : a.label),
                subtitle: Text(
                    '${a.topic}  →  ${a.payload}${a.retain ? '  [retain]' : ''}'),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit, size: 18),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EditActionScreen(a)),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete, size: 18, color: Colors.red),
              onPressed: () {
                store.actions.remove(a);
                store.save();
              },
            ),
            ElevatedButton(
              onPressed: () => store.publish(a.topic, a.payload,
                  retain: a.retain, qos: a.qos),
              child: const Text('发送'),
            ),
            const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}
