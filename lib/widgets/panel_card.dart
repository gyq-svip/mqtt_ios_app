// 通用控件渲染：把 PanelWidget 按类型画成卡片，全部绑定 MQTT 主题。
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import 'chart_painter.dart';

const int kIconCount = 16;

/// 纯 switch 返回编译期常量图标（iOS 图标 tree-shake 要求）
IconData iconByIndex(int i) {
  switch (i) {
    case 1:
      return Icons.power_settings_new;
    case 2:
      return Icons.lightbulb_outline;
    case 3:
      return Icons.thermostat;
    case 4:
      return Icons.water_drop;
    case 5:
      return Icons.flash_on;
    case 6:
      return Icons.sensors_outlined;
    case 7:
      return Icons.tv_outlined;
    case 8:
      return Icons.wifi;
    case 9:
      return Icons.lock_outline;
    case 10:
      return Icons.air;
    case 11:
      return Icons.local_fire_department;
    case 12:
      return Icons.visibility_outlined;
    case 13:
      return Icons.garage_outlined;
    case 14:
      return Icons.volume_up;
    case 15:
      return Icons.vibration;
    default:
      return Icons.bluetooth;
  }
}

IconData iconFor(PanelWidget w) {
  if (w.icon >= 1 && w.icon <= kIconCount) return iconByIndex(w.icon);
  switch (w.type) {
    case PanelWidgetType.group:
      return Icons.dashboard_outlined;
    case PanelWidgetType.switcher:
      return Icons.power_settings_new;
    case PanelWidgetType.button:
      return Icons.touch_app_outlined;
    case PanelWidgetType.value:
      return Icons.speed_outlined;
    case PanelWidgetType.chart:
      return Icons.show_chart;
    case PanelWidgetType.log:
      return Icons.article_outlined;
    case PanelWidgetType.slider:
      return Icons.tune;
    case PanelWidgetType.indicator:
      return Icons.lightbulb_outline;
    case PanelWidgetType.joystick:
      return Icons.sports_esports_outlined;
    case PanelWidgetType.text:
      return Icons.text_fields;
  }
}

Color accentOf(PanelWidget w, ColorScheme cs) =>
    w.color == 0 ? cs.primary : Color(w.color);

String fmtTime(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
}

class PanelCard extends StatelessWidget {
  final PanelWidget w;
  final int index;
  final double height;
  final bool freeMode;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onTap;

  const PanelCard({
    super.key,
    required this.w,
    required this.index,
    required this.height,
    required this.onEdit,
    required this.onDelete,
    this.freeMode = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    final accent = accentOf(w, cs);

    // 编辑模式下屏蔽卡片内部交互（避免拖动时误触发开关/按钮）
    Widget shell = AbsorbPointer(
      absorbing: store.editing,
      child: _CardShell(accent: accent, child: _body(context, store, accent)),
    );
    if (store.editing && onTap != null) {
      shell = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: shell,
      );
    }

    return Stack(
      children: [
        shell,
        if (store.editing)
          Positioned(
            top: 1,
            right: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _miniBtn(Icons.edit, accent, onEdit),
                _miniBtn(Icons.close, cs.error, onDelete),
                if (!freeMode) _dragHandle(accent),
              ],
            ),
          ),
      ],
    );
  }

  Widget _miniBtn(IconData icon, Color c, VoidCallback cb) => GestureDetector(
        onTap: cb,
        child: Container(
          margin: const EdgeInsets.only(left: 2),
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
              color: c.withOpacity(0.22), shape: BoxShape.circle),
          child: Icon(icon, size: 13, color: c),
        ),
      );

  Widget _dragHandle(Color accent) => Draggable<int>(
        data: index,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: 150,
            child: Opacity(
              opacity: 0.85,
              child: _CardShell(
                  accent: accent,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(w.title,
                        style: const TextStyle(fontSize: 12),
                        overflow: TextOverflow.ellipsis),
                  )),
            ),
          ),
        ),
        childWhenDragging: Opacity(
            opacity: 0.3,
            child: _CardShell(
                accent: accent,
                child: SizedBox(
                    height: height,
                    child: Center(
                        child: Text(w.title,
                            style: TextStyle(color: accent, fontSize: 12)))))),
        child: Container(
          margin: const EdgeInsets.only(left: 2),
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
              color: accent.withOpacity(0.22), shape: BoxShape.circle),
          child: Icon(Icons.drag_indicator, size: 13, color: accent),
        ),
      );

  Widget _body(BuildContext context, AppStore store, Color accent) {
    final shell = _bodyInner(context, store, accent);
    // 窄卡片（1/4 行）内容紧凑化，避免文字被裁
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 110) return shell;
      return MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(0.86)),
        child: shell,
      );
    });
  }

  Widget _bodyInner(BuildContext context, AppStore store, Color accent) {
    switch (w.type) {
      case PanelWidgetType.group:
        return _GroupBody(w: w, accent: accent, h: height);
      case PanelWidgetType.switcher:
        return _SwitchBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.button:
        return _ButtonBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.value:
        return _ValueBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.chart:
        return _ChartBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.log:
        return _LogBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.slider:
        return _SliderBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.indicator:
        return _IndicatorBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.joystick:
        return _JoystickBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.text:
        return _TextBody(w: w, store: store, accent: accent, h: height);
    }
  }
}

class _CardShell extends StatelessWidget {
  final Color accent;
  final Widget child;
  const _CardShell({required this.accent, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withOpacity(dark ? 0.14 : 0.09),
            Theme.of(context).cardColor,
          ],
        ),
        border: Border.all(color: accent.withOpacity(dark ? 0.30 : 0.22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

Widget _title(String s, Color c, {double size = 12}) => Text(
      s,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: c),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

Widget _sub(String s, Color c) => Text(
      s,
      style: TextStyle(fontSize: 9, color: c.withOpacity(0.6)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

// ---------------- 分组标题 ----------------
class _GroupBody extends StatelessWidget {
  final PanelWidget w;
  final Color accent;
  final double h;
  const _GroupBody({required this.w, required this.accent, required this.h});
  @override
  Widget build(BuildContext context) {
    final on = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          Container(
              width: 3,
              height: (h * 0.45).clamp(12.0, 26.0),
              decoration: BoxDecoration(
                  color: accent, borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Icon(iconFor(w), size: 16, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.title,
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold, color: on),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                if (w.text.isNotEmpty && h > 44)
                  Text(w.text,
                      style: TextStyle(
                          fontSize: 9, color: on.withOpacity(0.55)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 开关 ----------------
class _SwitchBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _SwitchBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    final on = raw.isEmpty
        ? false
        : isOnValue(extractValue(raw, w.jsonPath), w.valueOn);
    final sw = Transform.scale(
      scale: h < 52 ? 0.56 : (h < 70 ? 0.68 : 0.8),
      child: Switch(
        value: on,
        activeColor: accent,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        onChanged: store.editing
            ? null
            : (v) => store.publish(
                w.pubTopic.trim().isEmpty
                    ? w.topic.trim()
                    : w.pubTopic.trim(),
                v ? w.payloadOn : w.payloadOff,
                retain: w.retain,
                qos: w.qos),
      ),
    );
    // 迷你高度：单行显示「图标 + 标题 + 开关」
    if (h < 58) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
        child: Row(children: [
          Icon(iconFor(w), size: 12, color: accent),
          const SizedBox(width: 4),
          Expanded(child: _title(w.title, accent, size: 10)),
          sw,
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 6, 7, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 13, color: accent),
            const SizedBox(width: 4),
            Expanded(child: _title(w.title, accent, size: 11)),
          ]),
          const Spacer(),
          Row(children: [
            if (h > 76)
              Text(on ? '已开启' : '已关闭',
                  style: TextStyle(
                      fontSize: 10,
                      color: on
                          ? accent
                          : Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withOpacity(0.5))),
            const Spacer(),
            sw,
          ]),
        ],
      ),
    );
  }
}

// ---------------- 按钮（支持超小尺寸） ----------------
class _ButtonBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _ButtonBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final tiny = h < 70; // 迷你/超小/小：只留按钮本体，不做多余标题行
    final label = w.title.isEmpty ? '发送' : w.title;
    final fs = h < 40 ? 9.5 : (h < 70 ? 11.0 : 12.0);
    return Padding(
      padding: EdgeInsets.all(tiny ? 2 : 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!tiny) ...[
            Row(children: [
              Icon(iconFor(w), size: 13, color: accent),
              const SizedBox(width: 4),
              Expanded(child: _title(label, accent, size: 11)),
            ]),
            const Spacer(),
          ],
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: accent.withOpacity(0.85),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(tiny ? 7 : 10)),
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: store.editing
                  ? null
                  : () => store.publish(w.pubTopic.trim(), w.payload,
                      retain: w.retain, qos: w.qos),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label,
                  style: TextStyle(fontSize: fs),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 数值 ----------------
class _ValueBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _ValueBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    var v = raw.isEmpty ? null : parseDouble(raw, w.jsonPath);
    // 重启后 latest 为空时，回退到持久化的历史最后一点，避免一直显示 --
    if (v == null) {
      final hist = store.seriesPoints(w.topic.trim(), w.jsonPath);
      if (hist.isNotEmpty) v = hist.last.v;
    }
    final txt = v == null ? '--' : v.toStringAsFixed(w.decimals);
    // 迷你/超小：单行「标题 … 数值」
    if (h < 58) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(iconFor(w), size: 11, color: accent),
            const SizedBox(width: 3),
            Expanded(child: _title(w.title, accent, size: 10)),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: txt,
                    style: TextStyle(
                        fontSize: h < 44 ? 13 : 15,
                        fontWeight: FontWeight.bold,
                        color: accent)),
                TextSpan(
                    text: w.unit,
                    style: TextStyle(fontSize: 9, color: accent.withOpacity(0.8))),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      );
    }
    final fs = (h * 0.28).clamp(15.0, 32.0);
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 6, 9, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 12, color: accent),
            const SizedBox(width: 4),
            Expanded(child: _title(w.title, accent, size: 10)),
          ]),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(txt,
                    style: TextStyle(
                        fontSize: fs,
                        fontWeight: FontWeight.bold,
                        height: 1,
                        color: accent)),
              ),
              const SizedBox(width: 3),
              Text(w.unit,
                  style: TextStyle(fontSize: 10, color: accent.withOpacity(0.8))),
            ],
          ),
          if (h > 104)
            _sub(w.topic, Theme.of(context).colorScheme.onSurface),
        ],
      ),
    );
  }
}

// ---------------- 多序列曲线 ----------------
class _ChartBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _ChartBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final specs = w.series.isEmpty
        ? [
            ChartSeries(
                label: w.title,
                topic: w.topic,
                jsonPath: w.jsonPath,
                unit: w.unit,
                color: w.color == 0 ? cs.primary.value : w.color)
          ]
        : w.series;

    final lines = <ChartLine>[];
    final legends = <Widget>[];
    double? globalLo;
    double? globalHi;
    for (final s in specs) {
      final all = store.seriesPoints(s.topic.trim(), s.jsonPath);
      final pts = all.length > w.maxPoints
          ? all.sublist(all.length - w.maxPoints)
          : all;
      if (pts.isNotEmpty) {
        final lo = pts.map((e) => e.v).reduce((a, b) => a < b ? a : b);
        final hi = pts.map((e) => e.v).reduce((a, b) => a > b ? a : b);
        globalLo = globalLo == null ? lo : (lo < globalLo ? lo : globalLo);
        globalHi = globalHi == null ? hi : (hi > globalHi ? hi : globalHi);
      }
      lines.add(ChartLine(s.label, pts, Color(s.color), s.min, s.max));
    }

    // 计算每条线的 Y 轴范围
    final resolved = <ChartLine>[];
    for (int i = 0; i < lines.length; i++) {
      final l = lines[i];
      final s = specs[i];
      double lo = s.min;
      double hi = s.max;
      if (w.sharedAxis && globalLo != null && globalHi != null) {
        lo = globalLo;
        hi = globalHi;
      } else if (s.autoRange && l.points.isNotEmpty) {
        lo = l.points.map((e) => e.v).reduce((a, b) => a < b ? a : b);
        hi = l.points.map((e) => e.v).reduce((a, b) => a > b ? a : b);
        final pad = ((hi - lo).abs() < 0.001 ? 1.0 : (hi - lo) * 0.18);
        lo -= pad;
        hi += pad;
      }
      resolved.add(ChartLine(l.label, l.points, l.color, lo, hi));
      final last = l.points.isEmpty ? null : l.points.last.v;
      legends.add(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 3, color: l.color),
          const SizedBox(width: 4),
          Text(
            '${l.label.isEmpty ? "曲线" : l.label} ${last == null ? "--" : last.toStringAsFixed(w.decimals)}${s.unit}',
            style: TextStyle(fontSize: 9, color: cs.onSurface.withOpacity(0.75)),
          ),
        ],
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 13, color: accent),
            const SizedBox(width: 5),
            Expanded(child: _title(w.title, accent, size: 11)),
          ]),
          if (h > 90) ...[
            const SizedBox(height: 3),
            Wrap(spacing: 10, runSpacing: 2, children: legends),
          ],
          const SizedBox(height: 4),
          Expanded(
            child: CustomPaint(
              painter: ChartPainter(lines: resolved, dark: dark),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 日志窗口 ----------------
class _LogBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _LogBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final logs = store.logsFor(w.filter).reversed.take(80).toList();
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 13, color: accent),
            const SizedBox(width: 5),
            Expanded(child: _title(w.title, accent, size: 11)),
            _sub(w.filter.isEmpty ? '全部' : w.filter, cs.onSurface),
          ]),
          const SizedBox(height: 4),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: cs.surface.withOpacity(0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: logs.isEmpty
                  ? Center(
                      child: Text('暂无消息',
                          style: TextStyle(
                              fontSize: 10,
                              color: cs.onSurface.withOpacity(0.4))))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      itemCount: logs.length,
                      itemBuilder: (_, i) {
                        final e = logs[i];
                        final c = e.dir == 'in'
                            ? const Color(0xFF66BB6A)
                            : e.dir == 'out'
                                ? const Color(0xFF42A5F5)
                                : const Color(0xFFFFA726);
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 1),
                          child: RichText(
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            text: TextSpan(
                              style: const TextStyle(
                                  fontFamily: 'monospace', fontSize: 9),
                              children: [
                                TextSpan(
                                    text: '${fmtTime(e.ts)} ',
                                    style: TextStyle(
                                        color: cs.onSurface.withOpacity(0.45))),
                                TextSpan(
                                    text: '${e.dir.toUpperCase().padRight(3)} ',
                                    style: TextStyle(
                                        color: c, fontWeight: FontWeight.bold)),
                                TextSpan(
                                    text: '${e.topic}  ${e.payload}',
                                    style: TextStyle(color: cs.onSurface)),
                              ],
                            ),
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

// ---------------- 滑杆 ----------------
class _SliderBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _SliderBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  State<_SliderBody> createState() => _SliderBodyState();
}

class _SliderBodyState extends State<_SliderBody> {
  late double _v;
  @override
  void initState() {
    super.initState();
    _v = (widget.w.min + widget.w.max) / 2;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tpl = widget.w.payload.isEmpty ? '{v}' : widget.w.payload;
    final text = tpl.replaceAll('{v}', _v.toStringAsFixed(widget.w.decimals));
    final compact = widget.h < 58;
    final slider = SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 3,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
      ),
      child: Slider(
        value: _v.clamp(widget.w.min, widget.w.max),
        min: widget.w.min,
        max: widget.w.max,
        activeColor: widget.accent,
        onChanged:
            widget.store.editing ? null : (v) => setState(() => _v = v),
        onChangeEnd: widget.store.editing
            ? null
            : (v) => widget.store.publish(
                widget.w.pubTopic.trim(),
                tpl.replaceAll('{v}', v.toStringAsFixed(widget.w.decimals)),
                retain: widget.w.retain,
                qos: widget.w.qos),
      ),
    );
    final valueText = Text(
        _v.toStringAsFixed(widget.w.decimals) + widget.w.unit,
        style: TextStyle(
            fontSize: compact ? 11 : 12,
            fontWeight: FontWeight.bold,
            color: widget.accent));
    if (compact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
        child: Row(children: [
          Icon(iconFor(widget.w), size: 11, color: widget.accent),
          const SizedBox(width: 3),
          Expanded(child: _title(widget.w.title, widget.accent, size: 10)),
          Expanded(flex: 2, child: slider),
          valueText,
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 5, 9, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(widget.w), size: 12, color: widget.accent),
            const SizedBox(width: 4),
            Expanded(child: _title(widget.w.title, widget.accent, size: 10)),
            valueText,
          ]),
          SizedBox(
            height: (widget.h * 0.3).clamp(20.0, 32.0),
            child: slider,
          ),
          if (widget.h > 96) _sub('${widget.w.pubTopic} → $text', cs.onSurface),
        ],
      ),
    );
  }
}

// ---------------- 状态指示灯 ----------------
class _IndicatorBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _IndicatorBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    final on = raw.isEmpty
        ? false
        : isOnValue(extractValue(raw, w.jsonPath), w.valueOn);
    final c = on
        ? accent
        : Theme.of(context).colorScheme.onSurface.withOpacity(0.3);
    final dot = Container(
      width: h < 48 ? 9 : 12,
      height: h < 48 ? 9 : 12,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );
    if (h < 56) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 6, 0),
        child: Row(children: [
          dot,
          const SizedBox(width: 6),
          Expanded(child: _title(w.title, accent, size: 10)),
          Text(on ? 'ON' : 'OFF',
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.bold, color: c)),
        ]),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 6, 9, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 13, color: accent),
            const SizedBox(width: 4),
            Expanded(child: _title(w.title, accent, size: 11)),
          ]),
          const Spacer(),
          Row(children: [
            dot,
            const SizedBox(width: 7),
            Text(on ? 'ON' : 'OFF',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: c)),
            const Spacer(),
            if (h > 86) _sub(w.topic, Theme.of(context).colorScheme.onSurface),
          ]),
        ],
      ),
    );
  }
}

// ---------------- 摇杆 ----------------
class _JoystickBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _JoystickBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  State<_JoystickBody> createState() => _JoystickBodyState();
}

class _JoystickBodyState extends State<_JoystickBody> {
  double _x = 0;
  double _y = 0;
  Timer? _timer;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _send() {
    final tpl = widget.w.payload.isEmpty
        ? '{"x":{x},"y":{y}}'
        : widget.w.payload;
    final xs = _x.toStringAsFixed(2);
    final ys = _y.toStringAsFixed(2);
    final text = tpl
        .replaceAll('{x}', xs)
        .replaceAll('{y}', ys)
        .replaceAll('{v}', xs);
    if (widget.w.pubTopic.trim().isNotEmpty) {
      widget.store.publish(widget.w.pubTopic.trim(), text,
          retain: widget.w.retain, qos: widget.w.qos);
    }
    if (widget.w.joyTopicX.trim().isNotEmpty) {
      widget.store.publish(widget.w.joyTopicX.trim(), xs);
    }
    if (widget.w.joyTopicY.trim().isNotEmpty) {
      widget.store.publish(widget.w.joyTopicY.trim(), ys);
    }
  }

  void _update(Offset local, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = (size.shortestSide / 2) - 18;
    if (r <= 0) return;
    var dx = (local.dx - cx) / r;
    var dy = (local.dy - cy) / r;
    final len = (dx * dx + dy * dy);
    if (len > 1) {
      final k = 1 / (len > 0 ? _sqrt(len) : 1);
      dx *= k;
      dy *= k;
    }
    setState(() {
      _x = dx;
      _y = dy;
    });
    if (widget.w.joySendContinuous) {
      final now = DateTime.now();
      if (now.difference(_last).inMilliseconds >=
          widget.w.joyIntervalMs.clamp(30, 2000)) {
        _last = now;
        _send();
      }
    }
  }

  double _sqrt(double v) {
    var x = v;
    for (int i = 0; i < 12; i++) {
      x = (x + v / x) / 2;
    }
    return x;
  }

  void _release() {
    if (!widget.w.joySendContinuous) _send();
    if (widget.w.joyReturnCenter) {
      setState(() {
        _x = 0;
        _y = 0;
      });
      if (widget.w.joySendContinuous) {
        widget.store.publish(
            widget.w.pubTopic.trim(),
            (widget.w.payload.isEmpty ? '{"x":{x},"y":{y}}' : widget.w.payload)
                .replaceAll('{x}', '0.00')
                .replaceAll('{y}', '0.00')
                .replaceAll('{v}', '0.00'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = !widget.store.editing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 5),
      child: Column(
        children: [
          Row(children: [
            Icon(iconFor(widget.w), size: 13, color: widget.accent),
            const SizedBox(width: 5),
            Expanded(
                child: _title(widget.w.title, widget.accent, size: 11)),
            Text('${_x.toStringAsFixed(2)}, ${_y.toStringAsFixed(2)}',
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: cs.onSurface.withOpacity(0.6))),
          ]),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final size = Size(box.maxWidth, box.maxHeight);
                final cx = size.width / 2;
                final cy = size.height / 2;
                final r = (size.shortestSide / 2) - 18;
                return GestureDetector(
                  onPanDown: enabled
                      ? (d) => _update(d.localPosition, size)
                      : null,
                  onPanUpdate: enabled
                      ? (d) => _update(d.localPosition, size)
                      : null,
                  onPanEnd: enabled ? (_) => _release() : null,
                  onPanCancel: enabled ? _release : null,
                  child: CustomPaint(
                    painter: _JoystickPainter(
                        accent: widget.accent,
                        x: _x,
                        y: _y,
                        cx: cx,
                        cy: cy,
                        radius: r < 10 ? 10 : r,
                        onSurface: cs.onSurface),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),
          if (widget.h > 130)
            _sub('${widget.w.pubTopic}  ${widget.w.payload}', cs.onSurface),
        ],
      ),
    );
  }
}

class _JoystickPainter extends CustomPainter {
  final Color accent;
  final double x, y, cx, cy, radius;
  final Color onSurface;
  const _JoystickPainter({
    required this.accent,
    required this.x,
    required this.y,
    required this.cx,
    required this.cy,
    required this.radius,
    required this.onSurface,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(cx, cy);
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = accent.withOpacity(0.08)
          ..style = PaintingStyle.fill);
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = accent.withOpacity(0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
    canvas.drawLine(
        Offset(cx - radius, cy),
        Offset(cx + radius, cy),
        Paint()
          ..color = onSurface.withOpacity(0.15)
          ..strokeWidth = 1);
    canvas.drawLine(
        Offset(cx, cy - radius),
        Offset(cx, cy + radius),
        Paint()
          ..color = onSurface.withOpacity(0.15)
          ..strokeWidth = 1);
    final knob = Offset(cx + x * radius, cy + y * radius);
    canvas.drawLine(center, knob,
        Paint()..color = accent.withOpacity(0.5)..strokeWidth = 2);
    canvas.drawCircle(
        knob,
        16,
        Paint()
          ..color = accent.withOpacity(0.30)
          ..style = PaintingStyle.fill);
    canvas.drawCircle(knob, 13, Paint()..color = accent);
    canvas.drawCircle(
        knob,
        13,
        Paint()
          ..color = Colors.white.withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _JoystickPainter oldDelegate) =>
      oldDelegate.x != x ||
      oldDelegate.y != y ||
      oldDelegate.radius != radius ||
      oldDelegate.accent != accent;
}

// ---------------- 文本 / 状态 ----------------
class _TextBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _TextBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final hasTopic = w.topic.trim().isNotEmpty;
    final raw = hasTopic
        ? extractValue(store.latest[w.topic.trim()] ?? '', w.jsonPath)
        : '';
    final r = hasTopic && w.rules.isNotEmpty
        ? applyRules(w.rules, raw, w.text)
        : (
            text: hasTopic ? w.text.replaceAll('{v}', raw) : w.text,
            color: 0,
          );
    final display = r.text.isEmpty ? (w.title.isEmpty ? raw : w.title) : r.text;
    final c = r.color == 0 ? (hasTopic ? cs.onSurface : accent) : Color(r.color);
    final align = w.align == 0
        ? TextAlign.left
        : w.align == 2
            ? TextAlign.right
            : TextAlign.center;
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      alignment: w.align == 0
          ? Alignment.centerLeft
          : w.align == 2
              ? Alignment.centerRight
              : Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: w.align == 0
            ? CrossAxisAlignment.start
            : w.align == 2
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.center,
        children: [
          Text(
            display,
            textAlign: align,
            style: TextStyle(
                fontSize: w.fontSize.clamp(9.0, 48.0),
                fontWeight: FontWeight.w600,
                color: c),
            maxLines: h < 46 ? 1 : 3,
            overflow: TextOverflow.ellipsis,
          ),
          if (hasTopic && h > 54 && w.title.isNotEmpty)
            Text(w.title,
                style: TextStyle(
                    fontSize: 9, color: cs.onSurface.withOpacity(0.5))),
        ],
      ),
    );
  }
}
