// 红外遥控器控件：自定义按键网格，点一下把编码按模板发出去。
// 编码来自「管理 → 红外学习」，也可以手填任意内容（不一定是红外码）。
import 'package:flutter/material.dart';

import '../app_store.dart';
import '../models.dart';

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

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final btns =
        w.remoteButtons.isEmpty ? defaultRemoteButtons() : w.remoteButtons;
    final cols = w.remoteCols.clamp(2, 6);
    final showTitle = h > 58;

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
                Text('${btns.length} 键',
                    style: TextStyle(
                        fontSize: 8.5,
                        color: cs.onSurface.withOpacity(0.45))),
              ],
            ),
            const SizedBox(height: 4),
          ],
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final rows = (btns.length / cols).ceil();
                if (rows == 0) return const SizedBox.shrink();
                final cw = (box.maxWidth - _gap * (cols - 1)) / cols;
                final ch = (box.maxHeight - _gap * (rows - 1)) / rows;
                return Column(
                  children: [
                    for (int r = 0; r < rows; r++) ...[
                      if (r > 0) const SizedBox(height: _gap),
                      Row(
                        children: [
                          for (int c = 0; c < cols; c++) ...[
                            if (c > 0) const SizedBox(width: _gap),
                            SizedBox(
                              width: cw < 0 ? 0 : cw,
                              height: ch < 0 ? 0 : ch,
                              child: (r * cols + c) < btns.length
                                  ? _key(context, btns[r * cols + c], accent, ch)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _key(BuildContext context, RemoteButton b, Color accent, double ch) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = b.color != 0 ? Color(b.color) : accent;
    final fs = (ch * 0.30).clamp(9.0, 15.0);
    return Material(
      color: c.withOpacity(dark ? 0.16 : 0.12),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: store.editing ? null : () => _send(context, b),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: c.withOpacity(0.42)),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            b.label.isEmpty ? '按键' : b.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: fs,
              height: 1.1,
              fontWeight: FontWeight.w600,
              color: c,
            ),
          ),
        ),
      ),
    );
  }

  void _send(BuildContext context, RemoteButton b) {
    if (w.pubTopic.trim().isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            duration: Duration(milliseconds: 1500),
            content: Text('这个遥控还没填「发布主题」，先在编辑里填 ir/<节点>/cmd')));
      return;
    }
    store.haptic();
    final tpl = w.payload.trim().isEmpty
        ? '{"cmd":"send","code":"{code}"}'
        : w.payload;
    final body = tpl
        .replaceAll('{code}', _escape(b.code))
        .replaceAll('{label}', b.label);
    store.publish(w.pubTopic.trim(), body,
        retain: w.retain, qos: w.qos, op: '${w.title} · ${b.label}', kind: '遥控');
  }

  static String _escape(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}
