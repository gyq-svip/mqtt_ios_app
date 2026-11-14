// 遥控器按键编辑器：增删按键、改名字 / 编码 / 颜色，支持从红外学习库导入。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../models.dart';

class _BtnEdit {
  final TextEditingController label;
  final TextEditingController code;
  final TextEditingController hold; // 长按毫秒，空/0 = 不支持长按
  int color;
  int icon;
  String role; // 保留标准键位，编辑后仍能回到仿真布局

  _BtnEdit(RemoteButton b)
      : label = TextEditingController(text: b.label),
        code = TextEditingController(text: b.code),
        hold = TextEditingController(text: b.holdMs > 0 ? '${b.holdMs}' : ''),
        color = b.color,
        icon = b.icon,
        role = b.role;

  int get holdMs => int.tryParse(hold.text.trim()) ?? 0;

  RemoteButton toButton() => RemoteButton(
        label: label.text.trim(),
        code: code.text.trim(),
        color: color,
        icon: icon,
        role: role,
        holdMs: holdMs,
      );

  void dispose() {
    label.dispose();
    code.dispose();
    hold.dispose();
  }
}

const List<Color> _palette = [
  Color(0xFF26C6DA),
  Color(0xFF42A5F5),
  Color(0xFF66BB6A),
  Color(0xFFFFA726),
  Color(0xFFEF5350),
  Color(0xFFAB47BC),
  Color(0xFFEC407A),
  Color(0xFF607D8B),
];

class RemoteEditScreen extends StatefulWidget {
  final PanelWidget widget;

  const RemoteEditScreen(this.widget, {super.key});

  @override
  State<RemoteEditScreen> createState() => _RemoteEditScreenState();
}

class _RemoteEditScreenState extends State<RemoteEditScreen> {
  late List<_BtnEdit> _btns;
  late int _cols;

  @override
  void initState() {
    super.initState();
    _cols = widget.widget.remoteCols.clamp(2, 6);
    final src = widget.widget.remoteButtons.isEmpty
        ? defaultRemoteButtons()
        : widget.widget.remoteButtons;
    _btns = src.map((e) => _BtnEdit(e)).toList();
  }

  @override
  void dispose() {
    for (final b in _btns) {
      b.dispose();
    }
    super.dispose();
  }

  void _add([RemoteButton? from]) {
    setState(() => _btns.add(_BtnEdit(from ??
        RemoteButton(label: '按键${_btns.length + 1}', code: ''))));
  }

  /// 一键套用空调模板：替换成常用键（温度±/风速±/模式/摆风/睡眠/定时）
  Future<void> _applyAcTemplate() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('套用空调模板'),
        content: const Text(
            '会用 13 个空调常用键替换当前按键列表：\n'
            '电源 / 温度- / 温度+ / 风速- / 风速+ /\n'
            '制冷 / 制热 / 除湿 / 送风 / 自动 / 摆风 / 睡眠 / 定时\n\n'
            '当前列表里已学的编码会被清空，之后逐个重新学习即可（学完记得备份）。\n'
            '个别特殊键（比如"强力""节能"）可以先套模板，再点「加一个按键」补。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('套用')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      for (final b in _btns) {
        b.dispose();
      }
      _btns = defaultAcButtons().map((e) => _BtnEdit(e)).toList();
      _cols = 3;   // 空调键用 3 列更像真遥控
    });
  }

  Future<void> _importFromLibrary() async {
    final store = Provider.of<AppStore>(context, listen: false);
    if (store.irCodes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('红外库里还没有编码，先在上一个页面「开始学习」')));
      return;
    }
    await showModalBottomSheet<void>(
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
              child: Text('从红外库选一个编码',
                  style:
                      TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in store.irCodes)
                    ListTile(
                      dense: true,
                      title: Text(c.name.isEmpty ? '未命名' : c.name,
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(c.code,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontFamily: 'monospace', fontSize: 10)),
                      trailing: const Icon(Icons.add_circle_outline, size: 18),
                      onTap: () {
                        Navigator.pop(ctx);
                        _add(RemoteButton(
                            label: c.name.isEmpty ? '按键' : c.name,
                            code: c.code));
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickColor(_BtnEdit b) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final c in _palette)
                GestureDetector(
                  onTap: () {
                    setState(() => b.color = c.value);
                    Navigator.pop(ctx);
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: b.color == c.value
                          ? Border.all(color: Colors.white, width: 2.4)
                          : null,
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () {
                  setState(() => b.color = 0);
                  Navigator.pop(ctx);
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Theme.of(ctx).colorScheme.outline, width: 1.4),
                  ),
                  child: const Icon(Icons.format_color_reset, size: 16),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _save() {
    final w = PanelWidget.fromJson(widget.widget.toJson());
    w.remoteCols = _cols;
    w.remoteButtons = _btns
        .map((e) => e.toButton())
        .where((e) => e.label.isNotEmpty || e.code.isNotEmpty)
        .toList();
    // 仿真布局需要更高的卡片：标准区(音量+频道+方向键+功能≈257) + 自定义行
    final hasStandard = w.remoteButtons
        .any((e) => e.role.isNotEmpty && isStandardRole(e.role));
    final customCount = w.remoteButtons
        .where((e) => !(e.role.isNotEmpty && isStandardRole(e.role)))
        .length;
    final customRows = (customCount / _cols).ceil();
    double need = 20.0;
    if (hasStandard) need += 30 + 8 + 39 + 39 + 140 + 39 + 8 + 120; // 电源+音量+频道+方向+功能+数字键
    need += customRows * 37.0;
    need += 14;
    if (w.h < need) w.h = need;
    Navigator.pop(context, w);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('遥控器按键'),
        actions: [
          TextButton(
            onPressed: () {
              for (final b in _btns) {
                b.dispose();
              }
              _btns = defaultRemoteButtons().map((e) => _BtnEdit(e)).toList();
              setState(() {});
            },
            child: const Text('恢复默认', style: TextStyle(fontSize: 12)),
          ),
          TextButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Row(children: [
            const Text('每行按键数', style: TextStyle(fontSize: 12)),
            const SizedBox(width: 10),
            for (final c in [2, 3, 4, 5]) ...[
              ChoiceChip(
                label: Text('$c'),
                visualDensity: VisualDensity.compact,
                selected: _cols == c,
                onSelected: (_) => setState(() => _cols = c),
              ),
              const SizedBox(width: 5),
            ],
          ]),
          const SizedBox(height: 8),
          // 配置体检：这两项填错的话，学到的码永远发不出去
          if (!widget.widget.payload.contains('{code}') ||
              !widget.widget.pubTopic.contains('cmd'))
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.12),
                border: Border.all(color: Colors.orange.withOpacity(0.5)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⚠️ 配置有问题，学到的码发不出去：\n'
                    '${!widget.widget.pubTopic.contains('cmd') ? '• 发布主题应为 ir/living/cmd（当前：${widget.widget.pubTopic.isEmpty ? '空' : widget.widget.pubTopic}）\n' : ''}'
                    '${!widget.widget.payload.contains('{code}') ? '• 发送模板必须含 {code}（当前：${widget.widget.payload.isEmpty ? '空' : widget.widget.payload}）' : ''}',
                    style: const TextStyle(fontSize: 11, height: 1.5),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          widget.widget.pubTopic = 'ir/living/cmd';
                          widget.widget.payload =
                              '{"cmd":"send","code":"{code}"}';
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                duration: Duration(milliseconds: 1600),
                                content: Text('已修正：主题 ir/living/cmd，模板含 {code}')));
                      },
                      icon: const Icon(Icons.build_circle_outlined, size: 16),
                      label: const Text('一键修正'),
                    ),
                  ),
                ],
              ),
            ),
          Text(
            '编码支持：NEC:0x20DF10EF、RAW:9000,4500,... 或任意自定义内容。'
            '点按键时按控件的「发送模板」发出去（默认 {"cmd":"send","code":"{code}"}）。\n'
            '前 24 个标准键位（电视电源/机顶盒电源/音量±/频道±/上下左右/确定/菜单/返回/主页/数字0-9）会自动排成仿真遥控布局；'
            '其它键点「加一个按键」添加，会排在底部「自定义」区（右侧「每行按键数」只影响自定义区）。\n'
            '★ 最省事的学法：保存后回面板，直接「长按」某个按键 → 遥控器对准接收头按一下，'
            '学到的编码会自动绑定到这个键并保存。',
            style: TextStyle(
                fontSize: 10, height: 1.5, color: cs.onSurface.withOpacity(0.55)),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              // 只清编码、保留键位/名字/颜色，方便重新逐个学习
              final hasAny = _btns.any((b) => b.code.text.trim().isNotEmpty);
              if (!hasAny) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    duration: Duration(milliseconds: 1400),
                    content: Text('所有按键都还没有编码')));
                return;
              }
              setState(() {
                for (final b in _btns) {
                  b.code.text = '';
                }
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  duration: Duration(milliseconds: 1600),
                  content: Text('已清空全部编码（键位和名字保留），记得点「保存」')));
            },
            icon: const Icon(Icons.cleaning_services, size: 16),
            label: const Text('清空全部编码（重新学习）'),
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < _btns.length; i++) _row(i),
          const SizedBox(height: 6),
          Row(children: [
            OutlinedButton.icon(
              onPressed: () => _add(),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('加一个按键'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _importFromLibrary,
              icon: const Icon(Icons.sensors, size: 16),
              label: const Text('从红外库导入'),
            ),
          ]),
          const SizedBox(height: 8),
          // 一键套用空调模板（不用一个个加）
          OutlinedButton.icon(
            onPressed: _applyAcTemplate,
            icon: const Icon(Icons.ac_unit, size: 16),
            label: const Text('套用空调模板（温度/模式/风速/摆风…）'),
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 40)),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _row(int i) {
    final b = _btns[i];
    final cs = Theme.of(context).colorScheme;
    final c = b.color != 0 ? Color(b.color) : cs.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 6, 8),
        child: Column(
          children: [
            Row(children: [
              GestureDetector(
                onTap: () => _pickColor(b),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.withOpacity(0.5)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (isStandardRole(b.role))
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(remoteRoleLabel(b.role),
                      style: TextStyle(
                          fontSize: 9.5,
                          color: cs.primary,
                          fontWeight: FontWeight.w600)),
                ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: b.label,
                  style: const TextStyle(fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: '按键名字',
                    hintText: '电源 / 音量+',
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              IconButton(
                tooltip: '上移',
                icon: const Icon(Icons.arrow_upward, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: i == 0
                    ? null
                    : () => setState(() {
                          final x = _btns.removeAt(i);
                          _btns.insert(i - 1, x);
                        }),
              ),
              IconButton(
                tooltip: '下移',
                icon: const Icon(Icons.arrow_downward, size: 16),
                visualDensity: VisualDensity.compact,
                onPressed: i == _btns.length - 1
                    ? null
                    : () => setState(() {
                          final x = _btns.removeAt(i);
                          _btns.insert(i + 1, x);
                        }),
              ),
              IconButton(
                tooltip: '删除',
                icon: const Icon(Icons.close, size: 16, color: Colors.red),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() {
                  _btns.removeAt(i).dispose();
                }),
              ),
            ]),
            const SizedBox(height: 6),
            TextField(
              controller: b.code,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              decoration: const InputDecoration(
                labelText: '红外编码 / 自定义内容',
                hintText: 'NEC:0x20DF10EF',
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: b.hold,
              keyboardType: TextInputType.number,
              style: const TextStyle(fontSize: 11),
              decoration: const InputDecoration(
                labelText: '长按时长（毫秒，留空=3000）',
                hintText: '如 3000；投影仪开机/开关机这类要长按的键才需要调',
                helperText: '留空：轻点发 1 帧、长按 3000ms。填了以后轻点和长按都按这个时长发'
                    '（设备端本地连发，不受网络影响）',
                helperMaxLines: 2,
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
