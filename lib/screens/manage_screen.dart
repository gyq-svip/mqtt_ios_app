// 管理页：页面与分类、定时任务、场景、操作记录、数据维护。
// 原来的「调试」页已并入面板上的「调试台」控件，这里不再放全屏日志。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../models.dart';
import '../version.dart';
import 'ir_learn_screen.dart';
import 'task_edit_screen.dart';
import 'devices_screen.dart';
import 'help_screen.dart';
import 'wifi_setup_screen.dart';

class ManageScreen extends StatefulWidget {
  const ManageScreen({super.key});

  @override
  State<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends State<ManageScreen> {
  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 5,
      child: Column(
        children: [
          // ---- 快捷入口 ----
          Container(
            height: 62,
            padding: const EdgeInsets.only(top: 4),
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                _quick(context, Icons.hub_outlined, '设备管理', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const DevicesScreen()));
                }, cs),
                _quick(context, Icons.menu_book_outlined, '指令帮助', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const HelpScreen()));
                }, cs),
                _quick(context, Icons.wifi_password, '配 WiFi', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const WifiSetupScreen()));
                }, cs),
                _quick(context, Icons.sensors, '红外学习', () {
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const IrLearnScreen()));
                }, cs),
                _quick(context, Icons.alarm_add, '新建定时', () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const TaskEditScreen()));
                }, cs),
                _quick(context, Icons.auto_awesome_motion, '新建场景', () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const SceneEditScreen()));
                }, cs),
                _quick(context, Icons.create_new_folder_outlined, '新建页面',
                    () => _editPage(context, store, null), cs),
              ],
            ),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: const TextStyle(fontSize: 12),
            tabs: [
              const Tab(text: '页面'),
              Tab(text: '定时 ${store.tasks.length}'),
              Tab(text: '场景 ${store.scenes.length}'),
              const Tab(text: '记录'),
              const Tab(text: '数据'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _pagesTab(context, store),
                _tasksTab(context, store),
                _scenesTab(context, store),
                _opsTab(context, store),
                _dataTab(context, store),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quick(BuildContext context, IconData icon, String label,
      VoidCallback onTap, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 74,
          decoration: BoxDecoration(
            color: cs.primary.withOpacity(0.08),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: cs.primary),
              const SizedBox(height: 2),
              Text(label,
                  style: TextStyle(
                      fontSize: 9.5, color: cs.onSurface.withOpacity(0.8))),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- 页面 ----------------
  Widget _pagesTab(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Text('一个页面 = 一个房间 / 一类设备。分类相同的页面在标签栏里会归到一组。',
            style: TextStyle(
                fontSize: 10, height: 1.5, color: cs.onSurface.withOpacity(0.55))),
        const SizedBox(height: 8),
        for (int i = 0; i < store.pages.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 13,
                backgroundColor: cs.primary.withOpacity(0.14),
                child: Text('${i + 1}',
                    style: TextStyle(fontSize: 10, color: cs.primary)),
              ),
              title: Text(store.pages[i].name,
                  style: const TextStyle(fontSize: 13)),
              subtitle: Text(
                '${store.pages[i].cat.trim().isEmpty ? '未分类' : store.pages[i].cat}'
                ' · ${store.pages[i].widgets.length} 个控件'
                ' · ${store.pages[i].layout == PanelLayout.free ? '自由画布' : '自动网格'}',
                style: const TextStyle(fontSize: 10),
              ),
              onTap: () => _editPage(context, store, i),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '上移',
                    icon: const Icon(Icons.keyboard_arrow_up, size: 18),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: i == 0
                        ? null
                        : () => store.movePage(i, i - 1),
                  ),
                  IconButton(
                    tooltip: '下移',
                    icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: i == store.pages.length - 1
                        ? null
                        : () => store.movePage(i, i + 1),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () => _editPage(context, store, null),
          icon: const Icon(Icons.add, size: 17),
          label: const Text('新建页面'),
        ),
      ],
    );
  }

  /// 新建 / 编辑页面（idx == null 表示新建）
  Future<void> _editPage(
      BuildContext context, AppStore store, int? idx) async {
    final page = idx == null ? null : store.pages[idx];
    final name = TextEditingController(text: page?.name ?? '新页面');
    final cat = TextEditingController(text: page?.cat ?? '');
    var layout = page?.layout ?? PanelLayout.free;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(idx == null ? '新建页面' : '页面设置'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                    labelText: '页面名称', hintText: '客厅 / 卧室 / 灯', isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: cat,
                decoration: const InputDecoration(
                    labelText: '分类 / 房间（也当分组用）',
                    hintText: '客厅 / 灯类 / 传感器',
                    isDense: true),
              ),
              if (store.pageCats().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    children: store
                        .pageCats()
                        .map((c) => ActionChip(
                              label: Text(c,
                                  style: const TextStyle(fontSize: 10)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                cat.text = c;
                                setS(() {});
                              },
                            ))
                        .toList(),
                  ),
                ),
              const SizedBox(height: 12),
              Row(children: [
                ChoiceChip(
                  label: const Text('自由画布', style: TextStyle(fontSize: 10)),
                  selected: layout == PanelLayout.free,
                  onSelected: (_) => setS(() => layout = PanelLayout.free),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('自动网格', style: TextStyle(fontSize: 10)),
                  selected: layout == PanelLayout.grid,
                  onSelected: (_) => setS(() => layout = PanelLayout.grid),
                ),
              ]),
            ],
          ),
          actions: [
            if (idx != null && store.pages.length > 1)
              TextButton(
                onPressed: () {
                  store.removePage(idx);
                  Navigator.pop(context, false);
                },
                child: const Text('删除', style: TextStyle(color: Colors.red)),
              ),
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('保存')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final n = name.text.trim().isEmpty ? '新页面' : name.text.trim();
      if (idx == null) {
        store.addPage(n, layout);
        final i = store.pages.length - 1;
        store.setPageCat(i, cat.text);
        store.setPageLayout(i, layout);
      } else {
        store.renamePage(idx, n);
        store.setPageCat(idx, cat.text);
        store.setPageLayout(idx, layout);
      }
    }
    name.dispose();
    cat.dispose();
  }

  // ---------------- 定时 ----------------
  Widget _tasksTab(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Text('到点自动发消息 / 跑场景。App 在前台或后台常驻时生效（iOS 受系统限制）。',
            style: TextStyle(
                fontSize: 10, height: 1.5, color: cs.onSurface.withOpacity(0.55))),
        const SizedBox(height: 8),
        if (store.tasks.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('还没有定时任务',
                  style: TextStyle(
                      fontSize: 12, color: cs.onSurface.withOpacity(0.45))),
            ),
          ),
        for (final t in store.tasks)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              leading: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(t.timeText,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: t.enabled ? cs.primary : cs.onSurface.withOpacity(0.4))),
                  Text(t.repeatText,
                      style: TextStyle(
                          fontSize: 8.5,
                          color: cs.onSurface.withOpacity(0.5))),
                ],
              ),
              title: Text(t.name, style: const TextStyle(fontSize: 13)),
              subtitle: Text(_taskActionText(store, t),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10)),
              trailing: Switch(
                value: t.enabled,
                onChanged: (v) => store.setTaskEnabled(t, v),
              ),
              onTap: () async {
                await Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => TaskEditScreen(existing: t)));
              },
              onLongPress: () => _taskMenu(context, store, t),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.push(context,
                MaterialPageRoute(builder: (_) => const TaskEditScreen()));
          },
          icon: const Icon(Icons.add_alarm, size: 17),
          label: const Text('新建定时任务'),
        ),
      ],
    );
  }

  String _taskActionText(AppStore store, ScheduledTask t) {
    if (t.sceneId.isNotEmpty) {
      for (final s in store.scenes) {
        if (s.id == t.sceneId) return '执行场景「${s.name}」（${s.steps.length} 步）';
      }
      return '场景已删除';
    }
    return '${t.topic} → ${t.payload}';
  }

  Future<void> _taskMenu(
      BuildContext context, AppStore store, ScheduledTask t) async {
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('立即执行一次', style: TextStyle(fontSize: 13)),
              onTap: () {
                Navigator.pop(ctx);
                store.runTaskNow(t);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已执行')));
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('编辑', style: TextStyle(fontSize: 13)),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => TaskEditScreen(existing: t)));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.red),
              title: const Text('删除',
                  style: TextStyle(fontSize: 13, color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                store.removeTask(t);
              },
            ),
          ],
        ),
      ),
    );
  }

  // ---------------- 场景 ----------------
  Widget _scenesTab(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        Text('一组按顺序发的消息。手动一键执行，也能被定时任务调用 —— 以后做联动也从这里长。',
            style: TextStyle(
                fontSize: 10, height: 1.5, color: cs.onSurface.withOpacity(0.55))),
        const SizedBox(height: 8),
        if (store.scenes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text('还没有场景',
                  style: TextStyle(
                      fontSize: 12, color: cs.onSurface.withOpacity(0.45))),
            ),
          ),
        for (final s in store.scenes)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              leading: Icon(Icons.auto_awesome_motion,
                  size: 20, color: cs.primary),
              title: Text(s.name, style: const TextStyle(fontSize: 13)),
              subtitle: Text(
                s.steps.isEmpty
                    ? '还没有步骤'
                    : s.steps
                        .take(3)
                        .map((e) => '${e.topic}=${e.payload}')
                        .join('  ·  '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '执行',
                    icon: Icon(Icons.play_circle_outline,
                        size: 22, color: cs.primary),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () {
                      store.runScene(s);
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已执行「${s.name}」')));
                    },
                  ),
                  IconButton(
                    tooltip: '编辑',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => SceneEditScreen(existing: s)));
                    },
                  ),
                  IconButton(
                    tooltip: '删除',
                    icon:
                        const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () => store.removeScene(s),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.push(context,
                MaterialPageRoute(builder: (_) => const SceneEditScreen()));
          },
          icon: const Icon(Icons.add, size: 17),
          label: const Text('新建场景'),
        ),
      ],
    );
  }

  // ---------------- 记录 ----------------
  Widget _opsTab(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 0),
          child: Row(children: [
            Expanded(
              child: Text('谁在什么时候开关了什么（本地保存，最近 400 条）',
                  style: TextStyle(
                      fontSize: 10, color: cs.onSurface.withOpacity(0.55))),
            ),
            PopupMenuButton<String>(
              tooltip: '清理记录',
              icon: const Icon(Icons.delete_outline, size: 19),
              itemBuilder: (_) => const [
                PopupMenuItem(
                    value: '2h',
                    child: Text('清除 2 小时前', style: TextStyle(fontSize: 12))),
                PopupMenuItem(
                    value: '24h',
                    child:
                        Text('清除 24 小时前', style: TextStyle(fontSize: 12))),
                PopupMenuItem(
                    value: '7d',
                    child: Text('清除 7 天前', style: TextStyle(fontSize: 12))),
                PopupMenuItem(
                    value: 'all',
                    child: Text('全部清空', style: TextStyle(fontSize: 12))),
              ],
              onSelected: (v) {
                final d = v == '2h'
                    ? const Duration(hours: 2)
                    : v == '24h'
                        ? const Duration(hours: 24)
                        : v == '7d'
                            ? const Duration(days: 7)
                            : null;
                if (d == null) {
                  store.clearOps();
                } else {
                  store.clearOpsBefore(d);
                }
              },
            ),
          ]),
        ),
        Expanded(
          child: store.ops.isEmpty
              ? Center(
                  child: Text('还没有操作记录',
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurface.withOpacity(0.45))),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: store.ops.length,
                  itemBuilder: (_, i) => _opRow(context, store.ops[i]),
                ),
        ),
      ],
    );
  }

  Widget _opRow(BuildContext context, OpRecord r) {
    final cs = Theme.of(context).colorScheme;
    final d = DateTime.fromMillisecondsSinceEpoch(r.ts);
    String p(int n) => n.toString().padLeft(2, '0');
    final time = '${p(d.month)}-${p(d.day)} ${p(d.hour)}:${p(d.minute)}';
    final color = r.kind == '定时'
        ? const Color(0xFFFFA726)
        : r.kind == '遥控'
            ? const Color(0xFFAB47BC)
            : r.kind == '场景'
                ? const Color(0xFF66BB6A)
                : cs.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76,
            child: Text(time,
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    color: cs.onSurface.withOpacity(0.5))),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: color.withOpacity(0.16),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(r.kind,
                style: TextStyle(fontSize: 8.5, color: color)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.title,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600)),
                Text(r.detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9.5,
                        color: cs.onSurface.withOpacity(0.55))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 数据 ----------------
  Widget _dataTab(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        _dataTile(
          context,
          icon: Icons.article_outlined,
          title: '消息日志',
          subtitle: '共 ${store.logs.length} 条（面板上的调试台也能看）',
          onTap: () => _clearMenu(context, (d) {
            if (d == null) {
              store.clearLogs();
            } else {
              store.clearLogsBefore(d);
            }
          }, store.logs.isEmpty),
        ),
        _dataTile(
          context,
          icon: Icons.show_chart,
          title: '曲线历史',
          subtitle: '共 ${store.history.values.fold<int>(0, (a, b) => a + b.length)} 个点',
          onTap: () => _clearMenu(context, (d) {
            if (d == null) {
              store.clearHistory();
            } else {
              store.clearHistoryBefore(d);
            }
          }, store.history.isEmpty),
        ),
        _dataTile(
          context,
          icon: Icons.history,
          title: '操作记录',
          subtitle: '共 ${store.ops.length} 条',
          onTap: () => _clearMenu(context, (d) {
            if (d == null) {
              store.clearOps();
            } else {
              store.clearOpsBefore(d);
            }
          }, store.ops.isEmpty),
        ),
        const Divider(height: 20),
        _dataTile(
          context,
          icon: Icons.copy_all_outlined,
          title: '导出配置',
          subtitle: '把页面、控件、定时、红外库整份复制到剪贴板',
          onTap: () async {
            final s = await store.exportJson();
            await Clipboard.setData(ClipboardData(text: s));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('已复制配置（${(s.length / 1024).toStringAsFixed(1)} KB）')));
            }
          },
        ),
        _dataTile(
          context,
          icon: Icons.paste,
          title: '从剪贴板导入',
          subtitle: '粘贴之前导出的 JSON，会覆盖当前配置',
          onTap: () async {
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            final txt = data?.text ?? '';
            if (!context.mounted) return;
            if (txt.trim().isEmpty) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('剪贴板是空的')));
              return;
            }
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('导入配置'),
                content: const Text('会覆盖当前所有页面和设置，确定？'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('导入')),
                ],
              ),
            );
            if (ok == true) {
              final okd = await store.importJson(txt);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(okd ? '导入成功' : '导入失败：内容不是有效的配置')));
              }
            }
          },
        ),
        const Divider(height: 20),
        _dataTile(
          context,
          icon: Icons.restart_alt,
          title: '恢复默认布局',
          subtitle: '重新生成主面板和遥控器示例页（定时和红外库保留）',
          onTap: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('恢复默认'),
                content: const Text('当前页面和控件会被示例页替换，确定？'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('取消')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('恢复')),
                ],
              ),
            );
            if (ok == true) await store.resetToDefault();
          },
        ),
        const SizedBox(height: 18),
        Center(
          child: Text(kAppVersionText,
              style: TextStyle(
                  fontSize: 10, color: cs.onSurface.withOpacity(0.4))),
        ),
      ],
    );
  }

  Widget _dataTile(BuildContext context,
      {required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap}) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: Icon(icon, size: 20, color: cs.primary),
        title: Text(title, style: const TextStyle(fontSize: 13)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 10)),
        trailing: const Icon(Icons.chevron_right, size: 18),
        onTap: onTap,
      ),
    );
  }

  /// 清理时间范围选择
  Future<void> _clearMenu(BuildContext context,
      void Function(Duration? d) run, bool isEmpty) async {
    if (isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已经是空的')));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in <({String label, Duration? d})>[
              (label: '清除 2 小时前', d: const Duration(hours: 2)),
              (label: '清除 24 小时前', d: const Duration(hours: 24)),
              (label: '清除 7 天前', d: const Duration(days: 7)),
              (label: '全部清空', d: null),
            ])
              ListTile(
                dense: true,
                title: Text(e.label,
                    style: TextStyle(
                        fontSize: 13,
                        color: e.d == null ? Colors.red : null)),
                onTap: () {
                  Navigator.pop(ctx);
                  run(e.d);
                },
              ),
          ],
        ),
      ),
    );
  }
}
