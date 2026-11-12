import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import 'edit_relay_screen.dart';

class RelayScreen extends StatelessWidget {
  const RelayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final r in store.relays) _RelayCard(r),
          if (store.relays.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('还没有设备，点右下角 + 添加（如 relay1）',
                  style: TextStyle(color: Colors.grey)),
            ),
          const SizedBox(height: 60),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const EditRelayScreen(null)),
        ),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _RelayCard extends StatelessWidget {
  final RelayDevice r;
  const _RelayCard(this.r);

  static const _labels = ['第 1 路', '第 2 路', '第 3 路', '第 4 路'];
  static const _letters = ['A', 'B', 'C', 'D'];

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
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
                    r.name.isEmpty ? r.id : r.name,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit, size: 18),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => EditRelayScreen(r)),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                  onPressed: () => _confirmDelete(context, store, r),
                ),
              ],
            ),
            Text('ID: ${r.id}   状态主题: nodes/${r.id}/state',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 10),
            for (int i = 0; i < 4; i++)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${_labels[i]} (${_letters[i]})'),
                value: r.state[i],
                onChanged: (v) => store.toggleChannel(r, i, v),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _btn(context, 'A+B 开', () => store.groupOn(r, true, true)),
                _btn(context, 'A+B 关', () => store.groupOn(r, true, false)),
                _btn(context, 'A+B 切换', () => store.toggleGroup(r, true)),
                _btn(context, 'C+D 开', () => store.groupOn(r, false, true)),
                _btn(context, 'C+D 关', () => store.groupOn(r, false, false)),
                _btn(context, 'C+D 切换', () => store.toggleGroup(r, false)),
                _btn(context, '全部开', () => store.allOn(r, true)),
                _btn(context, '全部关', () => store.allOn(r, false)),
                _btn(context, '全部切换', () => store.toggleAll(r)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _btn(BuildContext ctx, String t, VoidCallback f) => ElevatedButton(
        onPressed: f,
        style: ElevatedButton.styleFrom(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
        child: Text(t, style: const TextStyle(fontSize: 12)),
      );

  void _confirmDelete(
      BuildContext context, AppStore store, RelayDevice r) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除设备'),
        content: Text('确认删除 ${r.name.isEmpty ? r.id : r.name}？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('取消')),
          TextButton(
            onPressed: () {
              store.relays.remove(r);
              store.save();
              Navigator.pop(context);
            },
            child: const Text('删除', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
