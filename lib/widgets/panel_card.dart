// 通用控件渲染：把 PanelWidget 按类型画成卡片，全部绑定 MQTT 主题。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import 'chart_painter.dart';

const int kIconCount = 16;

/// 纯 switch 返回编译期常量图标。iOS 的 icon tree-shaking 要求所有 IconData 是常量，
/// 所以不能用 IconData(codePoint) 动态构造，也不能用 constList[i] 变量索引取值。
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

/// w.icon = 0 用类型默认图标；1..kIconCount 对应 iconByIndex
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
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const PanelCard({
    super.key,
    required this.w,
    required this.index,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    final accent = accentOf(w, cs);

    if (w.type == PanelWidgetType.group) {
      return _GroupCard(
          w: w,
          index: index,
          accent: accent,
          onEdit: onEdit,
          onDelete: onDelete,
          store: store);
    }

    return Stack(
      children: [
        _CardShell(
          accent: accent,
          child: _body(context, store, accent),
        ),
        if (store.editing)
          Positioned(
            top: 2,
            right: 2,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _miniBtn(Icons.edit, accent, onEdit),
                _miniBtn(Icons.close, cs.error, onDelete),
                _dragHandle(accent),
              ],
            ),
          ),
      ],
    );
  }

  Widget _miniBtn(IconData icon, Color c, VoidCallback cb) => GestureDetector(
        onTap: cb,
        child: Container(
          margin: const EdgeInsets.only(left: 3),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
              color: c.withOpacity(0.18), shape: BoxShape.circle),
          child: Icon(icon, size: 15, color: c),
        ),
      );

  Widget _dragHandle(Color accent) => Draggable<int>(
        data: index,
        feedback: Material(
          color: Colors.transparent,
          child: SizedBox(
            width: 160,
            child: Opacity(
              opacity: 0.85,
              child: _CardShell(
                  accent: accent,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(iconFor(w), color: accent, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(w.title,
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis)),
                      ],
                    ),
                  )),
            ),
          ),
        ),
        childWhenDragging: Opacity(
          opacity: 0.3,
          child: _CardShell(accent: accent, child: _bodyStatic(accent)),
        ),
        child: Container(
          margin: const EdgeInsets.only(left: 3),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
              color: accent.withOpacity(0.18), shape: BoxShape.circle),
          child: Icon(Icons.drag_indicator, size: 15, color: accent),
        ),
      );

  Widget _bodyStatic(Color accent) => SizedBox(
        height: _height(),
        child: Center(
            child: Text(w.title,
                style: TextStyle(color: accent, fontSize: 13))),
      );

  double _height() {
    switch (w.type) {
      case PanelWidgetType.chart:
        return 196;
      case PanelWidgetType.log:
        return 210;
      case PanelWidgetType.group:
        return 56;
      case PanelWidgetType.value:
        return 108;
      case PanelWidgetType.slider:
        return 112;
      default:
        return 104;
    }
  }

  Widget _body(BuildContext context, AppStore store, Color accent) {
    switch (w.type) {
      case PanelWidgetType.switcher:
        return _SwitchBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.button:
        return _ButtonBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.value:
        return _ValueBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.chart:
        return _ChartBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.log:
        return _LogBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.slider:
        return _SliderBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.indicator:
        return _IndicatorBody(w: w, store: store, accent: accent, height: _height());
      case PanelWidgetType.group:
        return const SizedBox.shrink();
    }
  }
}

/// 统一卡片外壳
class _CardShell extends StatelessWidget {
  final Color accent;
  final Widget child;
  const _CardShell({required this.accent, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withOpacity(dark ? 0.14 : 0.09),
            Theme.of(context).cardColor,
          ],
        ),
        border: Border.all(color: accent.withOpacity(dark ? 0.28 : 0.2)),
        boxShadow: [
          BoxShadow(
            color: accent.withOpacity(dark ? 0.07 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

Widget _title(String s, Color c, {double size = 13}) => Text(
      s,
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: c),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

Widget _sub(String s, Color c) => Text(
      s,
      style: TextStyle(fontSize: 10, color: c.withOpacity(0.65)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );

// ---------------- 分组标题 ----------------
class _GroupCard extends StatelessWidget {
  final PanelWidget w;
  final int index;
  final Color accent;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final AppStore store;
  const _GroupCard(
      {required this.w,
      required this.index,
      required this.accent,
      required this.onEdit,
      required this.onDelete,
      required this.store});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 56,
      child: Stack(
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 26,
                decoration: BoxDecoration(
                    color: accent, borderRadius: BorderRadius.circular(4)),
              ),
              const SizedBox(width: 9),
              Icon(iconFor(w), size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(w.title,
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: cs.onSurface)),
                    if (w.text.isNotEmpty)
                      Text(w.text,
                          style: TextStyle(
                              fontSize: 10, color: cs.onSurface.withOpacity(0.55)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
            ],
          ),
          if (store.editing)
            Positioned(
              right: 0,
              top: 12,
              child: Row(children: [
                IconButton(
                    icon: Icon(Icons.edit, size: 17, color: accent),
                    onPressed: onEdit),
                IconButton(
                    icon: Icon(Icons.close, size: 17, color: cs.error),
                    onPressed: onDelete),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Draggable<int>(
                    data: index,
                    feedback: Material(
                      color: Colors.transparent,
                      child: Chip(
                        avatar: Icon(Icons.drag_indicator, size: 16, color: accent),
                        label: Text(w.title, style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                    childWhenDragging:
                        Icon(Icons.drag_indicator, size: 17, color: accent.withOpacity(0.3)),
                    child: Icon(Icons.drag_indicator, size: 17, color: accent),
                  ),
                ),
              ]),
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
  final double height;
  const _SwitchBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    final on = raw.isEmpty ? false : isOnValue(extractValue(raw, w.jsonPath), w.valueOn);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
            ]),
            const Spacer(),
            Row(
              children: [
                Text(on ? '已开启' : '已关闭',
                    style: TextStyle(
                        fontSize: 11,
                        color: on
                            ? accent
                            : Theme.of(context).colorScheme.onSurface.withOpacity(0.5))),
                const Spacer(),
                Transform.scale(
                  scale: 0.85,
                  child: Switch(
                    value: on,
                    activeColor: accent,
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
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 按钮 ----------------
class _ButtonBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _ButtonBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
            ]),
            const Spacer(),
            SizedBox(
              height: 36,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent.withOpacity(0.85),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11)),
                  padding: EdgeInsets.zero,
                ),
                onPressed: store.editing
                    ? null
                    : () => store.publish(w.pubTopic.trim(), w.payload,
                        retain: w.retain, qos: w.qos),
                child: const Text('发送', style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- 数值 ----------------
class _ValueBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _ValueBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    final v = raw.isEmpty ? null : parseDouble(raw, w.jsonPath);
    final txt = v == null ? '--' : v.toStringAsFixed(w.decimals);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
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
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                          height: 1,
                          color: accent)),
                ),
                const SizedBox(width: 4),
                Text(w.unit,
                    style: TextStyle(fontSize: 12, color: accent.withOpacity(0.8))),
              ],
            ),
            const SizedBox(height: 3),
            _sub(w.topic, Theme.of(context).colorScheme.onSurface),
          ],
        ),
      ),
    );
  }
}

// ---------------- 曲线 ----------------
class _ChartBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _ChartBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final all = store.history[w.topic.trim()] ?? <DataPoint>[];
    final pts = all.length > w.maxPoints
        ? all.sublist(all.length - w.maxPoints)
        : all;
    double lo = w.min;
    double hi = w.max;
    if (w.autoRange && pts.isNotEmpty) {
      lo = pts.map((e) => e.v).reduce((a, b) => a < b ? a : b);
      hi = pts.map((e) => e.v).reduce((a, b) => a > b ? a : b);
      final pad = ((hi - lo).abs() < 0.001 ? 1.0 : (hi - lo) * 0.2);
      lo -= pad;
      hi += pad;
    }
    final cs = Theme.of(context).colorScheme;
    final latest = pts.isEmpty ? null : pts.last.v;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
              if (latest != null)
                Text('${latest.toStringAsFixed(w.decimals)}${w.unit}',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: accent)),
            ]),
            const SizedBox(height: 6),
            Expanded(
              child: CustomPaint(
                painter: ChartPainter(
                  points: pts,
                  minV: lo,
                  maxV: hi,
                  color: accent,
                  dark: Theme.of(context).brightness == Brightness.dark,
                ),
                child: const SizedBox.expand(),
              ),
            ),
            const SizedBox(height: 2),
            _sub('${w.topic}  ·  ${pts.length} 点', cs.onSurface),
          ],
        ),
      ),
    );
  }
}

// ---------------- 日志窗口 ----------------
class _LogBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _LogBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final logs = store.logsFor(w.filter).reversed.take(60).toList();
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
              _sub(w.filter.isEmpty ? '全部消息' : '过滤: ${w.filter}',
                  cs.onSurface),
            ]),
            const SizedBox(height: 6),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: cs.surface.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: logs.isEmpty
                    ? Center(
                        child: Text('暂无消息',
                            style: TextStyle(
                                fontSize: 11,
                                color: cs.onSurface.withOpacity(0.4))))
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        itemCount: logs.length,
                        itemBuilder: (_, i) {
                          final e = logs[i];
                          final c = e.dir == 'in'
                              ? const Color(0xFF66BB6A)
                              : e.dir == 'out'
                                  ? const Color(0xFF42A5F5)
                                  : const Color(0xFFFFA726);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1.5),
                            child: RichText(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              text: TextSpan(
                                style: const TextStyle(
                                    fontFamily: 'monospace', fontSize: 10),
                                children: [
                                  TextSpan(
                                      text: '${fmtTime(e.ts)} ',
                                      style: TextStyle(
                                          color: cs.onSurface.withOpacity(0.45))),
                                  TextSpan(
                                      text: '${e.dir.toUpperCase().padRight(3)} ',
                                      style: TextStyle(
                                          color: c,
                                          fontWeight: FontWeight.bold)),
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
      ),
    );
  }
}

// ---------------- 滑杆 ----------------
class _SliderBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _SliderBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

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
    return SizedBox(
      height: widget.height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(widget.w), size: 15, color: widget.accent),
              const SizedBox(width: 6),
              Expanded(child: _title(widget.w.title, widget.accent)),
              Text(_v.toStringAsFixed(widget.w.decimals) + widget.w.unit,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: widget.accent)),
            ]),
            SizedBox(
              height: 28,
              child: Slider(
                value: _v.clamp(widget.w.min, widget.w.max),
                min: widget.w.min,
                max: widget.w.max,
                activeColor: widget.accent,
                onChanged: widget.store.editing
                    ? null
                    : (v) => setState(() => _v = v),
                onChangeEnd: widget.store.editing
                    ? null
                    : (v) => widget.store.publish(
                        widget.w.pubTopic.trim(),
                        tpl.replaceAll(
                            '{v}', v.toStringAsFixed(widget.w.decimals)),
                        retain: widget.w.retain,
                        qos: widget.w.qos),
              ),
            ),
            _sub('${widget.w.pubTopic} → $text', cs.onSurface),
          ],
        ),
      ),
    );
  }
}

// ---------------- 状态指示灯 ----------------
class _IndicatorBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double height;
  const _IndicatorBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.height});

  @override
  Widget build(BuildContext context) {
    final raw = store.latest[w.topic.trim()] ?? '';
    final on = raw.isEmpty ? false : isOnValue(extractValue(raw, w.jsonPath), w.valueOn);
    final c = on ? accent : Theme.of(context).colorScheme.onSurface.withOpacity(0.3);
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(iconFor(w), size: 15, color: accent),
              const SizedBox(width: 6),
              Expanded(child: _title(w.title, accent)),
            ]),
            const Spacer(),
            Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    boxShadow: on
                        ? [BoxShadow(color: c.withOpacity(0.7), blurRadius: 10)]
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                Text(on ? 'ON' : 'OFF',
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold, color: c)),
                const Spacer(),
                _sub(w.topic, Theme.of(context).colorScheme.onSurface),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
