// 全屏日志 + 任意消息发布：拿它测后续所有开发模块。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../widgets/panel_card.dart';

class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});

  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  final _topic = TextEditingController(text: 'cmd/broadcast');
  final _payload = TextEditingController(text: 'JDQallon');
  final _filter = TextEditingController();
  String _dir = 'all';

  @override
  void dispose() {
    _topic.dispose();
    _payload.dispose();
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    var logs = store.logsFor(_filter.text);
    if (_dir != 'all') logs = logs.where((e) => e.dir == _dir).toList();
    final view = logs.reversed.toList();

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          // ---- 手动发布 ----
          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('手动发布（可测任意模块）',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: cs.primary)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _topic,
                          decoration: const InputDecoration(
                              labelText: '主题',
                              isDense: true,
                              border: OutlineInputBorder()),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _payload,
                          decoration: const InputDecoration(
                              labelText: '内容',
                              isDense: true,
                              border: OutlineInputBorder()),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => store.publish(
                          _topic.text.trim(), _payload.text),
                      icon: const Icon(Icons.send, size: 16),
                      label: const Text('发布'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(children: [
            Icon(Icons.info_outline, size: 12, color: cs.primary.withOpacity(0.7)),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                '想让日志常驻面板？编辑模式 → 底部「调试台」，可以摆在任意位置',
                style: TextStyle(
                    fontSize: 9.5, color: cs.onSurface.withOpacity(0.5)),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          // ---- 过滤 ----
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    controller: _filter,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        hintText: '过滤主题 / 内容',
                        prefixIcon: Icon(Icons.search, size: 17),
                        isDense: true,
                        border: OutlineInputBorder()),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              DropdownButton<String>(
                value: _dir,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('全部')),
                  DropdownMenuItem(value: 'in', child: Text('接收')),
                  DropdownMenuItem(value: 'out', child: Text('发送')),
                  DropdownMenuItem(value: 'sys', child: Text('系统')),
                ],
                onChanged: (v) => setState(() => _dir = v ?? 'all'),
              ),
              PopupMenuButton<String>(
                tooltip: '清理日志',
                icon: const Icon(Icons.delete_outline, size: 19),
                onSelected: (v) {
                  final d = v == '2h'
                      ? const Duration(hours: 2)
                      : v == '24h'
                          ? const Duration(hours: 24)
                          : v == '7d'
                              ? const Duration(days: 7)
                              : null;
                  if (d == null) {
                    store.clearLogs();
                  } else {
                    store.clearLogsBefore(d);
                  }
                  setState(() {});
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                      value: '2h',
                      child: Text('清除 2 小时前', style: TextStyle(fontSize: 12))),
                  PopupMenuItem(
                      value: '24h',
                      child: Text('清除 24 小时前', style: TextStyle(fontSize: 12))),
                  PopupMenuItem(
                      value: '7d',
                      child: Text('清除 7 天前', style: TextStyle(fontSize: 12))),
                  PopupMenuItem(
                      value: 'all',
                      child: Text('全部清空', style: TextStyle(fontSize: 12))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          // ---- 日志列表 ----
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outline.withOpacity(0.25)),
              ),
              child: view.isEmpty
                  ? Center(
                      child: Text('暂无消息',
                          style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurface.withOpacity(0.45))))
                  : ListView.builder(
                      padding: const EdgeInsets.all(8),
                      itemCount: view.length,
                      itemBuilder: (_, i) {
                        final e = view[i];
                        final c = e.dir == 'in'
                            ? const Color(0xFF66BB6A)
                            : e.dir == 'out'
                                ? const Color(0xFF42A5F5)
                                : const Color(0xFFFFA726);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(fmtTime(e.ts),
                                  style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: cs.onSurface.withOpacity(0.5))),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                    color: c.withOpacity(0.18),
                                    borderRadius: BorderRadius.circular(4)),
                                child: Text(e.dir.toUpperCase(),
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9,
                                        fontWeight: FontWeight.bold,
                                        color: c)),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(e.topic,
                                        style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: cs.onSurface)),
                                    Text(e.payload,
                                        style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: c)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
