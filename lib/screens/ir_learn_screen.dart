// 红外学习 / 配对：让 ESP32 红外节点进入学习模式，收到编码后起名入库，
// 再一键加到遥控器控件上。全程只通过 MQTT 传，App 不碰硬件。
//
// 协议（节点前缀默认 ir/living）：
//   发 <node>/cmd  {"cmd":"learn","timeout":20}
//   节点回 <node>/code  {"code":"NEC:0x20DF10EF","proto":"NEC","bits":32}
//   发 <node>/cmd  {"cmd":"send","code":"NEC:0x20DF10EF"}
//   纯文本兜底：<node>/cmd 发 "LEARN" / "SEND NEC:0x20DF10EF"
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../models.dart';

class IrLearnScreen extends StatefulWidget {
  /// 非空时：学完不弹起名/入库，直接把编码回传给调用方（单个红外按钮用它绑定码）
  final void Function(String code)? onLearned;

  /// true = 打开这个页面就自动开始学习（面板上点按键学习时用它，省掉再点一次「开始学习」）
  final bool autoStart;

  const IrLearnScreen({super.key, this.onLearned, this.autoStart = false});

  @override
  State<IrLearnScreen> createState() => _IrLearnScreenState();
}

class _IrLearnScreenState extends State<IrLearnScreen> {
  late TextEditingController _node;
  AppStore? _store;
  bool _learning = false;
  int _left = 0;
  Timer? _tick;
  bool _autoStarted = false;
  /// 上次处理过的消息序号。用序号而不是内容判断"是否来了新消息"，
  /// 否则同一个按键重复学习时内容完全一样，会被当成没有新消息而不弹窗。
  int _lastSeq = 0;

  @override
  void initState() {
    super.initState();
    _node = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = Provider.of<AppStore>(context, listen: false);
    if (_store != s) {
      _store?.removeListener(_onStore);
      _store = s;
      s.addListener(_onStore);
      if (_node.text.isEmpty) _node.text = s.irNode;
    }
    // 自动开始：等首帧渲染完再触发，避免在 build 期间 setState
    if (widget.autoStart && !_autoStarted) {
      _autoStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_learning) _startLearn();
      });
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStore);
    _tick?.cancel();
    _node.dispose();
    super.dispose();
  }

  String get _codeTopic => '${_node.text.trim()}/code';

  /// 收到新编码：停掉学习、弹窗起名、入库
  void _onStore() {
    if (!_learning || !mounted) return;
    final raw = _store?.latest[_codeTopic];
    final seq = _store?.topicSeq[_codeTopic] ?? 0;
    // ★ 用「序号变化」判断有新消息；不比对内容，这样重复学习同一个按键也能正常弹窗
    if (raw == null || raw.isEmpty || seq == _lastSeq) return;
    _lastSeq = seq;
    final code = _extractCode(raw);
    _stopLearn();
    if (!mounted) return;
    if (widget.onLearned != null) {
      _saveCode('', code);
      return;
    }
    _askName(code);
  }

  String _extractCode(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is Map && j['code'] != null) return j['code'].toString();
    } catch (_) {}
    return raw.trim();
  }

  /// 备份：把红外库 + 所有遥控键的绑定导出到剪贴板（粘到微信/备忘录就能存）
  Future<void> _backup(AppStore store) async {
    final text = store.exportIrBackup();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('已备份到剪贴板'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('共 ${store.irCodes.length} 条编码 + 遥控键绑定，'
                  '已复制（${text.length} 字符）。'),
              const SizedBox(height: 8),
              const Text('请粘贴到微信「文件传输助手」/ 备忘录 / 文本文件保存。\n'
                  '将来换手机或重装 App，把这段文本复制回来点「恢复」即可。',
                  style: TextStyle(fontSize: 12)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('知道了')),
        ],
      ),
    );
  }

  /// 恢复：从剪贴板读备份文本，补回缺失的编码与按键绑定
  Future<void> _restore(AppStore store) async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('剪贴板是空的：先把备份文本复制进来再点「恢复」')));
      return;
    }
    int n;
    try {
      n = store.importIrBackup(text);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('恢复失败：内容不是有效备份（$e）')));
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(n > 0
            ? '已恢复 $n 项（只补空缺，不覆盖你现有已学的编码）'
            : '没有需要恢复的内容（现有编码都已存在）')));
  }

  void _startLearn() {
    final node = _node.text.trim();
    if (node.isEmpty) return;
    _store?.setIrNode(node);
    // ★ 关键修复：学习前必须先订阅 <node>/code，否则节点发回的编码 App 收不到
    _store?.subscribeTopic(_codeTopic);
    _store?.subscribeTopic('${node.trim()}/state');
    _lastSeq = _store?.topicSeq[_codeTopic] ?? 0;
    setState(() {
      _learning = true;
      _left = 20;
    });
    _store?.irLearnStart(seconds: 20);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _left--);
      if (_left <= 0) {
        _stopLearn();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('没收到编码：确认节点在线、红外接收头接线正确，'
                '并按着遥控器对准接收头再试一次')));
      }
    });
  }

  void _stopLearn() {
    _tick?.cancel();
    if (mounted) setState(() => _learning = false);
  }

  Future<void> _askName(String code) async {
    final ctl = TextEditingController(
        text: '按键${(_store?.irCodes.length ?? 0) + 1}');
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('收到红外编码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('给这个按键起个名字，之后在遥控器上显示',
                style: TextStyle(fontSize: 12)),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: '名字', hintText: '电源 / 音量+', isDense: true),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(code,
                  style:
                      const TextStyle(fontFamily: 'monospace', fontSize: 10)),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('丢弃')),
          FilledButton(
            onPressed: () => Navigator.pop(
                context, ctl.text.trim().isEmpty ? '按键' : ctl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctl.dispose();
    if (name == null) return;
    _saveCode(name, code);
  }

  void _saveCode(String name, String code) {
    if (widget.onLearned != null) {
      widget.onLearned!(code);
      if (mounted) Navigator.pop(context, code);
      return;
    }
    _store?.addIrCode(IrCode(
      id: 'ir${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      code: code,
      node: _node.text.trim(),
      ts: DateTime.now().millisecondsSinceEpoch,
    ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('已保存「$name」，可以加到遥控器上'),
        action: SnackBarAction(
          label: '加到遥控器',
          onPressed: () {
            final c = _store?.irCodes.first;
            if (c != null) _addToRemote(c);
          },
        ),
      ));
    }
  }

  Future<void> _manualAdd() async {
    final name = TextEditingController();
    final code = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('手动添加编码'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: name,
            decoration:
                const InputDecoration(labelText: '名字', isDense: true),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: code,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(
                labelText: '编码', hintText: 'NEC:0x20DF10EF', isDense: true),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('保存')),
        ],
      ),
    );
    if (ok == true && code.text.trim().isNotEmpty) {
      _saveCode(name.text.trim().isEmpty ? '按键' : name.text.trim(),
          code.text.trim());
    }
    name.dispose();
    code.dispose();
  }

  /// 把编码加成某个遥控器控件上的按键
  Future<void> _addToRemote(IrCode c) async {
    final store = _store;
    if (store == null) return;
    final targets = <({int page, PanelWidget w})>[];
    for (int i = 0; i < store.pages.length; i++) {
      for (final w in store.pages[i].widgets) {
        if (w.type == PanelWidgetType.remote) {
          targets.add((page: i, w: w));
        }
      }
    }
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('面板上还没有「红外遥控」控件：编辑模式 → 底部控件库 → 红外遥控')));
      return;
    }
    final pick = await showModalBottomSheet<({int page, PanelWidget w})>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text('加到哪个遥控器？',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            for (final t in targets)
              ListTile(
                dense: true,
                leading: const Icon(Icons.settings_remote, size: 20),
                title: Text(
                    t.w.title.isEmpty ? '红外遥控' : t.w.title,
                    style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                    '${store.pages[t.page].name} · ${t.w.remoteButtons.length} 键',
                    style: const TextStyle(fontSize: 10)),
                onTap: () => Navigator.pop(ctx, t),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pick == null) return;
    pick.w.remoteButtons.add(RemoteButton(
        label: c.name.isEmpty ? '按键' : c.name, code: c.code));
    final rows = (pick.w.remoteButtons.length / pick.w.remoteCols.clamp(2, 6))
        .ceil();
    final need = 26 + rows * 44.0 + 10;
    if (pick.w.h < need) pick.w.h = need;
    store.applyWidgetChange();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('已加到「${pick.w.title.isEmpty ? '红外遥控' : pick.w.title}」')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    final lastRaw = store.latest[_codeTopic];

    return Scaffold(
      appBar: AppBar(title: const Text('红外学习 / 配对')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _node,
            decoration: const InputDecoration(
              labelText: '红外节点主题前缀',
              hintText: 'ir/living',
              helperText: '学习/发送都走 <前缀>/cmd，编码从 <前缀>/code 回来',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            style: const TextStyle(fontSize: 13),
            onSubmitted: (v) => store.setIrNode(v),
          ),
          const SizedBox(height: 12),
          // ---- 学习按钮 ----
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.primary.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.primary.withOpacity(0.2)),
            ),
            child: Column(
              children: [
                Row(children: [
                  Icon(Icons.sensors, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _learning
                          ? '学习中… 把遥控器对准接收头按一下（还剩 $_left 秒）'
                          : '点下面按钮，然后对着红外接收头按遥控器上任意键',
                      style: TextStyle(
                          fontSize: 11.5,
                          height: 1.45,
                          color: cs.onSurface.withOpacity(0.8)),
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: FilledButton.icon(
                    onPressed: _learning ? _stopLearn : _startLearn,
                    icon: Icon(
                        _learning ? Icons.stop_circle_outlined : Icons.sensors,
                        size: 18),
                    label: Text(_learning ? '停止学习' : '开始学习'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (lastRaw != null && lastRaw.isNotEmpty)
            Text('最近收到 $_codeTopic：$lastRaw',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    color: cs.onSurface.withOpacity(0.5))),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton.icon(
              onPressed: _manualAdd,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('手动添加'),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () {
                final l =
                    (_store?.irCodes.isEmpty ?? true) ? null : _store!.irCodes.first;
                if (l == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('库里还没有编码')));
                  return;
                }
                _store?.irSend(l.code, op: '测试发送 ${l.name}');
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    duration: const Duration(milliseconds: 1200),
                    content: Text('已发送「${l.name}」')));
              },
              icon: const Icon(Icons.send, size: 16),
              label: const Text('发送第一条测试'),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Text('已学编码（${store.irCodes.length}）',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.bold)),
            const Spacer(),
            Text('点一行可测试 / 加到遥控器',
                style: TextStyle(
                    fontSize: 9.5, color: cs.onSurface.withOpacity(0.45))),
          ]),
          const SizedBox(height: 6),
          // ---- 备份 / 恢复（辛辛苦苦学的键别丢了）----
          Row(children: [
            OutlinedButton.icon(
              onPressed: () => _backup(store),
              icon: const Icon(Icons.save_alt, size: 15),
              label: const Text('备份', style: TextStyle(fontSize: 11)),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _restore(store),
              icon: const Icon(Icons.settings_backup_restore, size: 15),
              label: const Text('恢复', style: TextStyle(fontSize: 11)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('备份包含红外库 + 各遥控键的绑定',
                  style: TextStyle(
                      fontSize: 9, color: cs.onSurface.withOpacity(0.45))),
            ),
          ]),
          const SizedBox(height: 8),
          if (store.irCodes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 22),
              child: Center(
                child: Text('还没有编码，先点上面「开始学习」',
                    style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurface.withOpacity(0.45))),
              ),
            )
          else
            for (final c in store.irCodes) _codeTile(c),
          const SizedBox(height: 20),
          // ---- 协议说明 ----
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('MQTT 协议（自己写节点时按这个来）',
                style: TextStyle(fontSize: 12)),
            childrenPadding: const EdgeInsets.only(bottom: 10),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '① 学习\n'
                  '  发 ${_node.text.trim()}/cmd  {"cmd":"learn","timeout":20}\n'
                  '  节点回 ${_node.text.trim()}/code  {"code":"NEC:0x20DF10EF"}\n'
                  '② 发送\n'
                  '  发 ${_node.text.trim()}/cmd  {"cmd":"send","code":"NEC:0x20DF10EF"}\n'
                  '③ 纯文本兜底\n'
                  '  cmd 发 "LEARN" / "SEND NEC:0x20DF10EF"\n'
                  '④ 节点建议每 30 秒往 ${_node.text.trim()}/state 发一次 online（可选）',
                  style: const TextStyle(
                      fontFamily: 'monospace', fontSize: 10, height: 1.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _codeTile(IrCode c) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        title: Text(c.name.isEmpty ? '未命名' : c.name,
            style: const TextStyle(fontSize: 13)),
        subtitle: Text(c.code,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                color: cs.onSurface.withOpacity(0.6))),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: '测试发送',
              icon: const Icon(Icons.send, size: 17),
              onPressed: () {
                _store?.irSend(c.code, op: '测试 ${c.name}');
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    duration: const Duration(milliseconds: 1000),
                    content: Text('已发送「${c.name}」')));
              },
            ),
            IconButton(
              tooltip: '加到遥控器',
              icon: const Icon(Icons.playlist_add, size: 19),
              onPressed: () => _addToRemote(c),
            ),
            IconButton(
              tooltip: '删除',
              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
              onPressed: () => _store?.removeIrCode(c),
            ),
          ],
        ),
      ),
    );
  }
}
