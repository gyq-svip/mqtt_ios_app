// 红外遥控器控件：仿真遥控器布局（方向键十字 + 功能键 + 音量/频道 + 自定义键）。
// 标准键位由 RemoteButton.role 决定位置；自定义键（role 为空）排在底部。
// 编码来自「管理 → 红外学习」，也可以手填任意内容（不一定是红外码）。
import 'package:flutter/material.dart';

import '../app_store.dart';
import '../models.dart';
import '../screens/ir_learn_screen.dart';

/// 把「长按时长」写进发送报文：
/// - 模板里写了 {hold} → 直接替换（0 也替换成 0）
/// - 没写 {hold} 且 holdMs>0 → 在 JSON 末尾补 "hold":N
/// - 都没写 → 原样返回（普通轻点，固件只发 1 帧）
String applyHold(String body, int holdMs) {
  if (body.contains('{hold}')) {
    return body.replaceAll('{hold}', holdMs > 0 ? '$holdMs' : '0');
  }
  if (holdMs <= 0) return body;
  final t = body.trimRight();
  if (t.endsWith('}')) {
    final i = t.lastIndexOf('}');
    return '${t.substring(0, i)},"hold":$holdMs}';
  }
  return body;
}

class RemoteBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;

  const RemoteBody({
    super.key,
    required this.w,
    required this.store,
    required this.accent,
    required this.h,
  });

  static const double _gap = 5;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all =
        w.remoteButtons.isEmpty ? defaultRemoteButtons() : w.remoteButtons;

    // 按 role 拆成标准键（固定位置）和自定义键（底部网格）
    final byRole = <String, RemoteButton>{};
    final custom = <RemoteButton>[];
    for (final b in all) {
      if (b.role.isNotEmpty && isStandardRole(b.role)) {
        byRole.putIfAbsent(b.role, () => b);
      } else {
        custom.add(b);
      }
    }
    final total = all.length;
    final showTitle = h > 56;

    // 一个按键：填满父级宽度，给定高度；round 时为圆形（用于 OK 中心键）
    Widget k(RemoteButton? b, {bool round = false, double height = 34}) {
      if (b == null) return const SizedBox.shrink();
      final dark = Theme.of(context).brightness == Brightness.dark;
      final bound = b.code.trim().isNotEmpty;   // 是否已绑定红外编码
      // 未绑定的键用灰色，一眼看出"这个键还没学"
      final c = b.color != 0
          ? Color(b.color)
          : (bound ? accent : cs.onSurface.withOpacity(0.38));
      final fs = round ? 13.0 : 11.0;
      final name = b.label.isEmpty ? remoteRoleLabel(b.role) : b.label;
      return GestureDetector(
        // 长按开始连发 / 松手停止（像遥控车那样，按多久发多久）
        onLongPressStart: (store.editing || store.irLearnMode)
            ? null
            : (_) => _startRepeat(context, b),
        onLongPressEnd: (store.editing || store.irLearnMode)
            ? null
            : (_) => _stopRepeat(b),
        onLongPressCancel: (store.editing || store.irLearnMode)
            ? null
            : () => _stopRepeat(b),
        child: Material(
        color: c.withOpacity(dark ? 0.16 : 0.12),
        shape: round
            ? const CircleBorder()
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: InkWell(
          borderRadius: round
              ? BorderRadius.circular(40)
              : BorderRadius.circular(10),
          onTap: store.editing
              ? null
              : () => store.irLearnMode
                  ? _learn(context, b)   // 学习模式开：点一下就是学习
                  : _send(context, b),
          child: Container(
            height: height,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              shape: round ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: round ? null : BorderRadius.circular(10),
              border: Border.all(
                  color: c.withOpacity(round ? 0.5 : 0.42),
                  width: bound ? 1 : 1.4),
            ),
            child: Text(
              name,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: fs,
                height: 1.05,
                fontWeight: FontWeight.w600,
                color: c,
              ),
            ),
          ),
        ),
      ),
      );
    }

    // 一排两个（音量 / 频道）：各占一半宽
    Widget pair(String a, String bRole) => Row(
          children: [
            Expanded(child: k(byRole[a])),
            const SizedBox(width: _gap),
            Expanded(child: k(byRole[bRole])),
          ],
        );

    // 方向键十字：上 / 左·确定·右 / 下
    Widget dpad() => Column(
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center,
                children: [SizedBox(width: 56, child: k(byRole['up']))]),
            const SizedBox(height: _gap),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              SizedBox(width: 56, child: k(byRole['left'])),
              const SizedBox(width: _gap),
              SizedBox(width: 64, height: 64, child: k(byRole['ok'], round: true, height: 64)),
              const SizedBox(width: _gap),
              SizedBox(width: 56, child: k(byRole['right'])),
            ]),
            const SizedBox(height: _gap),
            Row(mainAxisAlignment: MainAxisAlignment.center,
                children: [SizedBox(width: 56, child: k(byRole['down']))]),
          ],
        );

    // 功能行：菜单 / 返回 / 主页
    Widget funcRow() => Row(
          children: [
            Expanded(child: k(byRole['menu'])),
            const SizedBox(width: _gap),
            Expanded(child: k(byRole['back'])),
            const SizedBox(width: _gap),
            Expanded(child: k(byRole['home'])),
          ],
        );

    // 数字键：3 列 × 4 行（123/456/789/ 0 ）；一个都没有就不显示
    Widget numberPad() {
      const rows = [
        ['num1', 'num2', 'num3'],
        ['num4', 'num5', 'num6'],
        ['num7', 'num8', 'num9'],
        ['', 'num0', ''],
      ];
      final any = rows.any(
          (r) => r.any((x) => x.isNotEmpty && byRole[x] != null));
      if (!any) return const SizedBox.shrink();
      return Column(
        children: [
          for (int r = 0; r < rows.length; r++) ...[
            if (r > 0) const SizedBox(height: 4),
            Row(
              children: [
                for (int c = 0; c < 3; c++) ...[
                  if (c > 0) const SizedBox(width: _gap),
                  Expanded(
                    child: rows[r][c].isEmpty
                        ? const SizedBox.shrink()
                        : k(byRole[rows[r][c]], height: 26),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    }

    // 自定义键网格（底部）
    Widget customArea() {
      if (custom.isEmpty) return const SizedBox.shrink();
      final cols = w.remoteCols.clamp(2, 6);
      final rows = (custom.length / cols).ceil();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Text('自定义',
              style: TextStyle(
                  fontSize: 9.5, color: cs.onSurface.withOpacity(0.42))),
          const SizedBox(height: 4),
          for (int r = 0; r < rows; r++) ...[
            if (r > 0) const SizedBox(height: _gap),
            Row(
              children: [
                for (int c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: _gap),
                  Expanded(
                    child: (r * cols + c) < custom.length
                        ? k(custom[r * cols + c], height: 32)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(7, showTitle ? 5 : 4, 7, 5),
      child: Column(
        children: [
          if (showTitle) ...[
            Row(
              children: [
                Icon(Icons.settings_remote, size: 12, color: accent),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    w.title.isEmpty ? '红外遥控' : w.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: w.titleSize > 0
                            ? w.titleSize.clamp(9.0, 20.0)
                            : 10.5,
                        fontWeight: FontWeight.w600,
                        color: accent),
                  ),
                ),
                // 学习模式开关：开 → 点任意按键即学习（连续学一整排）
                ListenableBuilder(
                  listenable: store,
                  builder: (ctx, _) {
                    final on = store.irLearnMode;
                    return Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: Tooltip(
                        message: on
                            ? '学习模式已开启：点按键=学习（3 分钟无操作自动关闭）'
                            : '点此开启学习模式：开启后点任意按键即学习，长按变回「长按发射」',
                        child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: store.editing
                            ? null
                            : () => store.toggleIrLearnMode(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: on ? accent.withOpacity(0.20) : null,
                            border: Border.all(
                                color: on
                                    ? accent
                                    : cs.onSurface.withOpacity(0.32)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            on ? '学习●开' : '学习',
                            style: TextStyle(
                                fontSize: 8.5,
                                height: 1.15,
                                fontWeight:
                                    on ? FontWeight.w700 : FontWeight.w500,
                                color: on
                                    ? accent
                                    : cs.onSurface.withOpacity(0.55)),
                          ),
                        ),
                      ),
                      ),
                    );
                  },
                ),
                Text('$total 键',
                    style: TextStyle(
                        fontSize: 8.5,
                        color: cs.onSurface.withOpacity(0.45))),
              ],
            ),
            const SizedBox(height: 4),
          ],
          Expanded(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                children: [
                  // 电源行：电视电源 + 机顶盒电源（有哪个就显示哪个）
                  if (byRole['power'] != null || byRole['power2'] != null) ...[
                    if (byRole['power'] != null && byRole['power2'] != null)
                      Row(children: [
                        Expanded(child: k(byRole['power'], height: 30)),
                        const SizedBox(width: _gap),
                        Expanded(child: k(byRole['power2'], height: 30)),
                      ])
                    else
                      Row(children: [
                        SizedBox(
                            width: 96,
                            child: k(byRole['power'] ?? byRole['power2'],
                                height: 30)),
                        const Spacer(),
                      ]),
                    const SizedBox(height: 8),
                  ],
                  pair('vol-', 'vol+'),
                  const SizedBox(height: _gap),
                  pair('ch-', 'ch+'),
                  const SizedBox(height: 8),
                  dpad(),
                  const SizedBox(height: 8),
                  funcRow(),
                  const SizedBox(height: 8),
                  numberPad(),
                  customArea(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 轻点：没配 holdMs 就发 1 帧；配了就按 holdMs 固定长按（点一下也能长按 2 秒）
  void _send(BuildContext context, RemoteButton b) =>
      _sendWith(context, b, b.holdMs > 0 ? b.holdMs : 0);

  /// 按住：让固件开始连发（status 会回「连发】开始」）
  void _startRepeat(BuildContext context, RemoteButton b) {
    if (w.pubTopic.trim().isEmpty) return;
    if (b.code.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1900),
            content: Text('这个键还没学编码：点标题栏「学习」开关，再点它')));
      return;
    }
    store.haptic();
    store.publish(w.pubTopic.trim(), '{"cmd":"start","code":"${_escape(b.code)}"}',
        retain: false,
        qos: w.qos,
        op: '${w.title} · ${b.label}（按住连发）',
        kind: '遥控');
  }

  /// 松手：让固件停止连发
  void _stopRepeat(RemoteButton b) {
    if (w.pubTopic.trim().isEmpty) return;
    store.publish(w.pubTopic.trim(), '{"cmd":"stop"}',
        retain: false, qos: w.qos, op: '${w.title} · 停止连发', kind: '遥控');
  }

  void _sendWith(BuildContext context, RemoteButton b, int holdMs) {
    if (w.pubTopic.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1500),
            content: Text('这个遥控还没填「发布主题」，先在编辑里填 ir/<节点>/cmd')));
      return;
    }
    // 还没学编码：提示去开「学习」开关，避免发出空内容
    if (b.code.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            duration: const Duration(milliseconds: 2100),
            content: Text(
                '「${b.label.isEmpty ? remoteRoleLabel(b.role) : b.label}」还没学编码：'
                '点标题栏的「学习」开关，再点这个键即可学习')));
      return;
    }
    store.haptic();
    final tpl = w.payload.trim().isEmpty
        ? '{"cmd":"send","code":"{code}"}'
        : w.payload;
    var body = tpl
        .replaceAll('{code}', _escape(b.code))
        .replaceAll('{label}', _escape(b.label));
    if (holdMs > 0) body = applyHold(body, holdMs);
    store.publish(w.pubTopic.trim(), body,
        retain: w.retain,
        qos: w.qos,
        op: '${w.title} · ${b.label}${holdMs > 0 ? ' (长按${holdMs}ms)' : ''}',
        kind: '遥控');
  }

  /// 长按某个按键 → 进入学习 → 学到的编码直接绑定到这个键
  Future<void> _learn(BuildContext context, RemoteButton b) async {
    if (w.pubTopic.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1600),
            content: Text('先在编辑里填「发布主题」ir/<节点>/cmd，再学习')));
      return;
    }
    final name = b.label.isEmpty ? remoteRoleLabel(b.role) : b.label;
    store.bumpIrLearnActivity();   // 每学一个键，学习模式的空闲倒计时重新计时
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => IrLearnScreen(
          autoStart: true,   // 打开即开始学习，省掉再点一次按钮
          onLearned: (c) {
            b.code = c;
            store.applyWidgetChange();
          },
        ),
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
            duration: const Duration(milliseconds: 1600),
            content: Text('「$name」已绑定：${b.code.isEmpty ? '（未学到）' : b.code}')));
    }
  }

  static String _escape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}

/// 单个红外按钮：点一下发射已绑定的编码；长按进入学习页把码写回这个按钮。
/// 只显示按键名（不显示要发的指令）。
class IrButtonBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;

  const IrButtonBody({
    super.key,
    required this.w,
    required this.store,
    required this.accent,
    required this.h,
  });

  bool get _hasCode => w.irCode.trim().isNotEmpty;

  void _fire(BuildContext context) {
    if (!_hasCode) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1700),
            content: Text('这个红外按钮还没绑定编码：长按按钮去学习，或在编辑里填/学编码')));
      return;
    }
    if (w.pubTopic.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1700),
            content: Text('还没填「发布主题」，先在编辑里填 ir/<节点>/cmd')));
      return;
    }
    store.haptic();
    final tpl = w.payload.trim().isEmpty
        ? '{"cmd":"send","code":"{code}"}'
        : w.payload;
    var body = tpl.replaceAll('{code}', _escape(w.irCode.trim()));
    body = applyHold(body, w.irHoldMs);   // 长按：仅当这个按钮设置了长按时长
    store.publish(w.pubTopic.trim(), body,
        retain: w.retain, qos: w.qos, op: '${w.title}（红外）', kind: '遥控');
  }

  Future<void> _learn(BuildContext context) async {
    final code = await Navigator.push<String?>(
      context,
      MaterialPageRoute(
        builder: (_) => IrLearnScreen(
          autoStart: true,
          onLearned: (c) {
            w.irCode = c;
            store.applyWidgetChange();
          },
        ),
      ),
    );
    if (code != null && code.isNotEmpty && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(milliseconds: 1700),
          content: Text('已绑定编码到「${w.title.isEmpty ? '红外按钮' : w.title}」')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final col = w.color != 0 ? Color(w.color) : accent;
    final name = w.title.isEmpty ? '红外按钮' : w.title;
    final fs = w.titleSize > 0
        ? w.titleSize.clamp(9.0, 22.0)
        : (h * 0.30).clamp(12.0, 22.0);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: _hasCode
            ? col.withOpacity(dark ? 0.18 : 0.14)
            : cs.surfaceContainerHighest.withOpacity(0.5),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: store.editing ? null : () => _fire(context),
          onLongPress: store.editing ? null : () => _learn(context),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _hasCode
                    ? col.withOpacity(0.5)
                    : cs.outline.withOpacity(0.5),
              ),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: fs,
                    fontWeight: FontWeight.w700,
                    color: _hasCode ? col : cs.onSurface.withOpacity(0.8),
                  ),
                ),
                if (!_hasCode) ...[
                  const SizedBox(height: 3),
                  Text(
                    '长按学习',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9.5,
                      color: cs.onSurface.withOpacity(0.5),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _escape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}
