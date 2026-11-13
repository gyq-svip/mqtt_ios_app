// 通用控件渲染：把 PanelWidget 按类型画成卡片，全部绑定 MQTT 主题。
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../mjpeg.dart';
import '../models.dart';
import 'chart_painter.dart';
import 'remote_card.dart';

const int kIconCount = 20;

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
    case 16:
      return Icons.videocam_outlined;
    case 17:
      return Icons.terminal;
    case 18:
      return Icons.speed;
    case 19:
      return Icons.settings_remote;
    case 20:
      return Icons.electric_car;
    default:
      return Icons.bluetooth;
  }
}

IconData iconFor(PanelWidget w) {
  if (w.icon >= 1 && w.icon <= kIconCount) return iconByIndex(w.icon);
  return iconForType(w.type);
}

/// 控件类型的默认图标（控件库、下拉框都用它）
IconData iconForType(PanelWidgetType t) {
  switch (t) {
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
    case PanelWidgetType.dpad:
      return Icons.gamepad_outlined;
    case PanelWidgetType.text:
      return Icons.text_fields;
    case PanelWidgetType.gauge:
      return Icons.speed;
    case PanelWidgetType.camera:
      return Icons.videocam_outlined;
    case PanelWidgetType.console:
      return Icons.terminal;
    case PanelWidgetType.remote:
      return Icons.settings_remote;
    case PanelWidgetType.irBtn:
      return Icons.sensors;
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
      case PanelWidgetType.dpad:
        return _DpadBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.text:
        return _TextBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.gauge:
        return _GaugeBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.camera:
        return _CameraBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.console:
        return _ConsoleBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.remote:
        return RemoteBody(w: w, store: store, accent: accent, h: height);
      case PanelWidgetType.irBtn:
        return IrButtonBody(w: w, store: store, accent: accent, h: height);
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

/// 控制标题字号：控件参数里设了就用设的，没设就按原来的默认值
double titlePx(PanelWidget w, double def) =>
    w.titleSize > 0 ? w.titleSize.clamp(8.0, 40.0) : def;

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
                        fontSize: titlePx(w, 14),
                        fontWeight: FontWeight.bold,
                        color: on),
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
    final cs = Theme.of(context).colorScheme;
    final raw = store.latest[w.topic.trim()] ?? '';
    final on = raw.isEmpty
        ? false
        : isOnValue(extractValue(raw, w.jsonPath), w.valueOn);
    final textOn = w.textOn.trim().isEmpty ? '已开启' : w.textOn.trim();
    final textOff = w.textOff.trim().isEmpty ? '已关闭' : w.textOff.trim();
    // 开=红、关=灰（可自定义）；没设主题色时也用红，一眼能看出状态
    final onColor = w.colorOn != 0
        ? Color(w.colorOn)
        : (w.color != 0 ? Color(w.color) : const Color(0xFFEF5350));
    final offColor =
        w.colorOff != 0 ? Color(w.colorOff) : cs.onSurface.withOpacity(0.32);
    final cur = on ? onColor : offColor;

    void toggle(bool v) {
      store.haptic();
      store.publish(
        w.pubTopic.trim().isEmpty ? w.topic.trim() : w.pubTopic.trim(),
        v ? w.payloadOn : w.payloadOff,
        retain: w.retain,
        qos: w.qos,
        op: '${w.title.isEmpty ? '开关' : w.title} ${v ? '开' : '关'}',
      );
    }

    return LayoutBuilder(builder: (context, box) {
      // 超小卡片：系统 Switch 有最小点击区域，会撑破 72px 的格子，
      // 这里换成一个自绘的小胶囊，照样能点。
      if (box.maxWidth < 100 || h < 44) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(children: [
            Expanded(child: _title(w.title, cur, size: titlePx(w, 9))),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: store.editing ? null : () => toggle(!on),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 30,
                height: 16,
                padding: const EdgeInsets.all(2),
                alignment: on ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: cur.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: cur.withOpacity(0.9), width: 1),
                ),
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: cur, shape: BoxShape.circle),
                ),
              ),
            ),
          ]),
        );
      }

      final sw = Transform.scale(
        scale: h < 52 ? 0.52 : (h < 70 ? 0.66 : 0.8),
        child: Switch(
          value: on,
          activeColor: Colors.white,
          activeTrackColor: onColor,
          inactiveThumbColor: Colors.white,
          inactiveTrackColor: offColor.withOpacity(0.45),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onChanged: store.editing ? null : toggle,
        ),
      );
      // 迷你高度：单行显示「图标 + 标题 + 开关」
      if (h < 58) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
          child: Row(children: [
            Icon(iconFor(w), size: 12, color: cur),
            const SizedBox(width: 4),
            Expanded(child: _title(w.title, cur, size: titlePx(w, 10))),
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
              Icon(iconFor(w), size: 13, color: cur),
              const SizedBox(width: 4),
              Expanded(child: _title(w.title, cur, size: titlePx(w, 11))),
            ]),
            const Spacer(),
            Row(children: [
              if (h > 66)
                Flexible(
                  child: Text(on ? textOn : textOff,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: cur)),
                ),
              const Spacer(),
              sw,
            ]),
          ],
        ),
      );
    });
  }
}

// ---------------- 按钮（支持超小尺寸 / 双态颜色 / 按住模式） ----------------
class _ButtonBody extends StatefulWidget {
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
  State<_ButtonBody> createState() => _ButtonBodyState();
}

class _ButtonBodyState extends State<_ButtonBody> {
  bool _down = false;
  Timer? _flash;

  @override
  void dispose() {
    _flash?.cancel();
    super.dispose();
  }

  PanelWidget get w => widget.w;

  Color get _onColor => w.colorOn != 0 ? Color(w.colorOn) : widget.accent;
  Color get _offColor => w.colorOff != 0 ? Color(w.colorOff) : widget.accent;

  String get _labelOff =>
      w.textOff.trim().isNotEmpty ? w.textOff.trim() : (w.title.isEmpty ? '发送' : w.title);
  String get _labelOn =>
      w.textOn.trim().isNotEmpty ? w.textOn.trim() : _labelOff;

  void _publish(String payload) {
    if (payload.trim().isEmpty) return;
    widget.store.haptic();
    widget.store.publish(w.pubTopic.trim(), payload,
        retain: w.retain,
        qos: w.qos,
        op: w.title.trim().isEmpty ? null : w.title.trim());
  }

  void _tap() {
    if (widget.store.editing) return;
    _publish(w.payload);
    // 点按模式：亮一下按下色/按下文字，让状态一眼可见
    _flash?.cancel();
    setState(() => _down = true);
    _flash = Timer(const Duration(milliseconds: 220), () {
      if (mounted) setState(() => _down = false);
    });
  }

  void _holdDown() {
    if (widget.store.editing) return;
    _flash?.cancel();
    setState(() => _down = true);
    _publish(w.payload);
  }

  void _holdUp() {
    if (!_down) return;
    setState(() => _down = false);
    _publish(w.payloadOff);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.h;
    final tiny = h < 70;
    final hold = w.buttonMode == 1;
    final bg = _down ? _onColor : _offColor;
    final fs = h < 34 ? 9.5 : (h < 46 ? 10.5 : (h < 70 ? 11.5 : 12.5));
    final label = _down ? _labelOn : _labelOff;

    // 当前状态：优先取订阅值，其次显示这条指令发的是什么
    final raw = w.topic.trim().isEmpty
        ? ''
        : extractValue(widget.store.latest[w.topic.trim()] ?? '', w.jsonPath);
    final stateText = raw.isNotEmpty
        ? raw
        : (w.payload.trim().isEmpty ? '' : w.payload.trim());

    final btn = AnimatedContainer(
      duration: const Duration(milliseconds: 90),
      decoration: BoxDecoration(
        color: bg.withOpacity(_down ? 0.95 : 0.85),
        borderRadius: BorderRadius.circular(tiny ? 7 : 10),
        boxShadow: _down
            ? [
                BoxShadow(
                    color: _onColor.withOpacity(0.45),
                    blurRadius: 10,
                    spreadRadius: 1)
              ]
            : null,
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
                fontSize: fs,
                height: 1.1,
                fontWeight: FontWeight.w600,
                color: Colors.white),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          if (h >= 40 && stateText.isNotEmpty)
            Text(
              stateText,
              style: TextStyle(
                  fontSize: (fs * 0.72).clamp(7.0, 9.5),
                  height: 1.1,
                  color: Colors.white.withOpacity(0.75)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );

    final inner = Padding(
      padding: EdgeInsets.all(tiny ? 2 : 6),
      child: tiny
          ? btn
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Icon(iconFor(w), size: 13, color: bg),
                  const SizedBox(width: 4),
                  Expanded(
                      child: _title(_labelOff, bg, size: titlePx(w, 11))),
                ]),
                const Spacer(),
                Expanded(flex: 3, child: btn),
              ],
            ),
    );

    if (widget.store.editing) return inner;
    if (hold) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _holdDown(),
        onTapUp: (_) => _holdUp(),
        onTapCancel: _holdUp,
        child: inner,
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: inner,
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
            Expanded(child: _title(w.title, accent, size: titlePx(w, 10))),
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
            Expanded(child: _title(w.title, accent, size: titlePx(w, 10))),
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
      lines.add(ChartLine(s.label, pts, Color(s.color), s.min, s.max,
          unit: s.unit, decimals: w.decimals));
    }

    // ---- 每条线各自的范围（共用轴时统一） ----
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
      resolved.add(ChartLine(l.label, l.points, l.color, lo, hi,
          unit: l.unit, decimals: l.decimals));
      final last = l.points.isEmpty ? null : l.points.last.v;
      legends.add(Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 9,
              height: 3,
              decoration: BoxDecoration(
                  color: l.color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 4),
          Text(
            '${l.label.isEmpty ? "曲线" : l.label} ${last == null ? "--" : last.toStringAsFixed(w.decimals)}${s.unit}',
            style: TextStyle(fontSize: 9, color: cs.onSurface.withOpacity(0.78)),
          ),
        ],
      ));
    }

    // 共用轴时只留一根刻度，否则每条线一根（都在左边、颜色对应）
    final drawLines = (w.sharedAxis && resolved.isNotEmpty)
        ? [
            for (final l in resolved)
              ChartLine(l.label, l.points, l.color, resolved.first.minV,
                  resolved.first.maxV,
                  unit: l.unit, decimals: l.decimals)
          ]
        : resolved;

    // 时间范围（底部刻度用）
    var startTs = 0;
    var endTs = 0;
    for (final l in resolved) {
      if (l.points.isEmpty) continue;
      final f = l.points.first.ts;
      final t = l.points.last.ts;
      if (startTs == 0 || f < startTs) startTs = f;
      if (t > endTs) endTs = t;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(9, 7, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(iconFor(w), size: 13, color: accent),
            const SizedBox(width: 5),
            Expanded(child: _title(w.title, accent, size: titlePx(w, 11))),
          ]),
          if (h > 96) ...[
            const SizedBox(height: 3),
            Wrap(spacing: 10, runSpacing: 2, children: legends),
          ],
          const SizedBox(height: 4),
          Expanded(
            child: CustomPaint(
              painter: ChartPainter(
                lines: drawLines,
                dark: dark,
                showAxis: w.axisLabels && h > 70,
                startTs: startTs,
                endTs: endTs,
              ),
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
            Expanded(child: _title(w.title, accent, size: titlePx(w, 11))),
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
            : (v) {
                widget.store.haptic();
                widget.store.publish(
                    widget.w.pubTopic.trim(),
                    tpl.replaceAll(
                        '{v}', v.toStringAsFixed(widget.w.decimals)),
                    retain: widget.w.retain,
                    qos: widget.w.qos,
                    op: '${widget.w.title} → ${v.toStringAsFixed(widget.w.decimals)}${widget.w.unit}');
              },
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
          Expanded(child: _title(widget.w.title, widget.accent, size: titlePx(widget.w, 10))),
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
            Expanded(child: _title(widget.w.title, widget.accent, size: titlePx(widget.w, 10))),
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
          Expanded(child: _title(w.title, accent, size: titlePx(w, 10))),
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
            Expanded(child: _title(w.title, accent, size: titlePx(w, 11))),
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
    final r = (size.shortestSide / 2) - 2;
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = !widget.store.editing;
    // 卡片变小时不再让标题/说明吃掉高度：小于 80 就只画摇杆本体，
    // 标题浮在左上角；摇杆本身按「能画多大就多大」，不会缩成一个小点。
    final compact = widget.h < 84;
    Widget dial() => Center(
          child: AspectRatio(
            aspectRatio: 1,
            child: LayoutBuilder(
              builder: (context, box) {
                final size = Size(box.maxWidth, box.maxHeight);
                final r = (size.shortestSide / 2) - 2;
                return GestureDetector(
                  onPanDown:
                      enabled ? (d) => _update(d.localPosition, size) : null,
                  onPanUpdate:
                      enabled ? (d) => _update(d.localPosition, size) : null,
                  onPanEnd: enabled ? (_) => _release() : null,
                  onPanCancel: enabled ? _release : null,
                  child: CustomPaint(
                    painter: _JoystickPainter(
                      accent: widget.accent,
                      x: _x,
                      y: _y,
                      cx: size.width / 2,
                      cy: size.height / 2,
                      radius: r.clamp(8.0, 240.0),
                      onSurface: cs.onSurface,
                      dark: dark,
                    ),
                    child: const SizedBox.expand(),
                  ),
                );
              },
            ),
          ),
        );

    if (compact) {
      return Padding(
        padding: const EdgeInsets.all(3),
        child: Stack(
          children: [
            Positioned.fill(child: dial()),
            if (widget.w.title.isNotEmpty)
              Positioned(
                left: 4,
                top: 2,
                child: IgnorePointer(
                  child: Text(widget.w.title,
                      style: TextStyle(
                          fontSize: titlePx(widget.w, 9),
                          fontWeight: FontWeight.w600,
                          color: widget.accent.withOpacity(0.85))),
                ),
              ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 4),
      child: Column(
        children: [
          Row(children: [
            Icon(iconFor(widget.w), size: 13, color: widget.accent),
            const SizedBox(width: 5),
            Expanded(
                child: _title(widget.w.title, widget.accent,
                    size: titlePx(widget.w, 11))),
            Text('${_x.toStringAsFixed(2)}, ${_y.toStringAsFixed(2)}',
                style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    color: cs.onSurface.withOpacity(0.6))),
          ]),
          Expanded(child: dial()),
          if (widget.h > 176)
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
  final bool dark;
  const _JoystickPainter({
    required this.accent,
    required this.x,
    required this.y,
    required this.cx,
    required this.cy,
    required this.radius,
    required this.onSurface,
    this.dark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(cx, cy);
    final rect = Rect.fromCircle(center: center, radius: radius);
    // 线宽/细节随半径缩放：小摇杆不再糊成一团，大摇杆也不会显得单薄
    final wOuter = math.max(1.0, radius * 0.055);

    // 底盘：径向渐变 + 外圈
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [
          accent.withOpacity(dark ? 0.20 : 0.14),
          accent.withOpacity(0.02),
        ]).createShader(rect),
    );
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = accent.withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = wOuter);

    // 8 向刻度（长/短交替，像手柄的防滑纹）；太小就省略
    if (radius > 20) {
      for (int i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final inner = radius * (i % 2 == 0 ? 0.84 : 0.90);
        final outer = radius * 0.95;
        canvas.drawLine(
          center + Offset(math.cos(a) * inner, math.sin(a) * inner),
          center + Offset(math.cos(a) * outer, math.sin(a) * outer),
          Paint()
            ..color = onSurface.withOpacity(i % 2 == 0 ? 0.28 : 0.14)
            ..strokeWidth = i % 2 == 0 ? wOuter * 0.8 : wOuter * 0.5
            ..strokeCap = StrokeCap.round,
        );
      }
      // 中间活动范围提示圈
      canvas.drawCircle(
          center,
          radius * 0.62,
          Paint()
            ..color = onSurface.withOpacity(0.10)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
    }

    // 方向连线
    final knob = Offset(cx + x * radius, cy + y * radius);
    canvas.drawLine(
        center,
        knob,
        Paint()
          ..color = accent.withOpacity(0.45)
          ..strokeWidth = math.max(1.5, radius * 0.075)
          ..strokeCap = StrokeCap.round);

    // 摇杆头：投影 + 渐变 + 白圈 + 高光（半径按底盘比例，带上下限，
    // 保证缩到 60px 时摇杆头也不会小到摸不到）
    var kr = (radius * 0.42).clamp(9.0, 34.0);
    if (kr > radius * 0.6) kr = radius * 0.6;
    canvas.drawCircle(
        knob + Offset(0, math.max(1.0, kr * 0.12)),
        kr,
        Paint()
          ..color = Colors.black.withOpacity(dark ? 0.42 : 0.18)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(2, kr * 0.18)));
    canvas.drawCircle(
      knob,
      kr,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.45),
          colors: [
            Color.lerp(accent, Colors.white, 0.55)!,
            accent,
            Color.lerp(accent, Colors.black, 0.28)!,
          ],
        ).createShader(Rect.fromCircle(center: knob, radius: kr)),
    );
    canvas.drawCircle(
        knob,
        kr,
        Paint()
          ..color = Colors.white.withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, kr * 0.07));
    if (kr > 12) {
      canvas.drawCircle(
          knob + Offset(-kr * 0.32, -kr * 0.36),
          kr * 0.26,
          Paint()..color = Colors.white.withOpacity(0.42));
    }
  }

  @override
  bool shouldRepaint(covariant _JoystickPainter oldDelegate) =>
      oldDelegate.x != x ||
      oldDelegate.y != y ||
      oldDelegate.radius != radius ||
      oldDelegate.accent != accent ||
      oldDelegate.dark != dark;
}

// ---------------- 方向键（遥控车用：上/下/左/右 + 中键） ----------------
class _DpadBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _DpadBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  State<_DpadBody> createState() => _DpadBodyState();
}

class _DpadBodyState extends State<_DpadBody> {
  int _pressed = -1; // 0上 1下 2左 3右 4中

  int _hit(Offset p, Size size) {
    final s = size.shortestSide;
    final c = Offset(size.width / 2, size.height / 2);
    final d = p - c;
    if (d.distance <= s * 0.16) return 4;
    if (d.dx.abs() > d.dy.abs()) return d.dx > 0 ? 3 : 2;
    return d.dy > 0 ? 1 : 0;
  }

  void _press(int i) {
    if (i == _pressed) return;
    final t = widget.w.pubTopic.trim();
    final keys = widget.w.dpadKeys();
    setState(() => _pressed = i);
    if (t.isNotEmpty && keys[i].isNotEmpty) {
      widget.store.haptic();
      widget.store.publish(t, keys[i],
          retain: widget.w.retain,
          qos: widget.w.qos,
          op: '${widget.w.title} ${['上', '下', '左', '右', '中'][i]}',
          kind: '遥控');
    }
  }

  void _release() {
    if (_pressed < 0) return;
    final t = widget.w.pubTopic.trim();
    final off = widget.w.payloadOff.trim();
    setState(() => _pressed = -1);
    if (off.isNotEmpty && t.isNotEmpty) {
      widget.store.publish(t, off,
          retain: widget.w.retain, qos: widget.w.qos);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = !widget.store.editing;
    final keys = widget.w.dpadKeys();
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Column(
        children: [
          Row(children: [
            Icon(iconFor(widget.w), size: 13, color: widget.accent),
            const SizedBox(width: 5),
            Expanded(
                child: _title(widget.w.title,
                    widget.accent, size: titlePx(widget.w, 11))),
            Text(
                _pressed < 0 ? '待按' : ['↑', '↓', '←', '→', '●'][_pressed],
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _pressed < 0
                        ? cs.onSurface.withOpacity(0.4)
                        : widget.accent)),
          ]),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              final size = Size(box.maxWidth, box.maxHeight);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanDown: enabled
                    ? (d) => _press(_hit(d.localPosition, size))
                    : null,
                onPanUpdate: enabled
                    ? (d) => _press(_hit(d.localPosition, size))
                    : null,
                onPanEnd: enabled ? (_) => _release() : null,
                onPanCancel: enabled ? _release : null,
                onTapUp: enabled
                    ? (d) {
                        _press(_hit(d.localPosition, size));
                        Future.delayed(
                            const Duration(milliseconds: 120), _release);
                      }
                    : null,
                child: CustomPaint(
                  painter: _DpadPainter(
                    accent: widget.accent,
                    onSurface: cs.onSurface,
                    dark: dark,
                    pressed: _pressed,
                  ),
                  child: const SizedBox.expand(),
                ),
              );
            }),
          ),
          if (widget.h > 150)
            _sub('${widget.w.pubTopic}  ${keys.join(" / ")}', cs.onSurface),
        ],
      ),
    );
  }
}

class _DpadPainter extends CustomPainter {
  final Color accent;
  final Color onSurface;
  final bool dark;
  final int pressed;
  const _DpadPainter({
    required this.accent,
    required this.onSurface,
    required this.dark,
    required this.pressed,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    if (s < 24) return;
    final center = Offset(size.width / 2, size.height / 2);
    final arm = s * 0.36;
    final pad = s * 0.98;
    final r = Radius.circular(s * 0.11);

    final vRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: arm, height: pad), r);
    final hRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: pad, height: arm), r);

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          accent.withOpacity(dark ? 0.20 : 0.14),
          accent.withOpacity(0.05),
        ],
      ).createShader(Rect.fromCenter(center: center, width: s, height: s));
    canvas.drawRRect(vRect, fillPaint);
    canvas.drawRRect(hRect, fillPaint);

    final stroke = Paint()
      ..color = accent.withOpacity(0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(vRect, stroke);
    canvas.drawRRect(hRect, stroke);

    // 按下高亮块
    if (pressed >= 0 && pressed <= 3) {
      final hl = Paint()..color = accent.withOpacity(0.38);
      final w = arm * 0.92;
      final len = s * 0.33;
      Rect rc;
      switch (pressed) {
        case 0:
          rc = Rect.fromCenter(
              center: Offset(center.dx, center.dy - pad / 2 + len / 2),
              width: w,
              height: len);
          break;
        case 1:
          rc = Rect.fromCenter(
              center: Offset(center.dx, center.dy + pad / 2 - len / 2),
              width: w,
              height: len);
          break;
        case 2:
          rc = Rect.fromCenter(
              center: Offset(center.dx - pad / 2 + len / 2, center.dy),
              width: len,
              height: w);
          break;
        default:
          rc = Rect.fromCenter(
              center: Offset(center.dx + pad / 2 - len / 2, center.dy),
              width: len,
              height: w);
      }
      canvas.drawRRect(
          RRect.fromRectAndRadius(rc, Radius.circular(s * 0.09)), hl);
    }

    // 四个箭头
    void arrow(Offset dir, bool on) {
      final tip = center + dir * (pad / 2 - s * 0.02);
      final base = center + dir * (pad / 2 - s * 0.20);
      final side = Offset(-dir.dy, dir.dx) * (s * 0.075);
      final path = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(base.dx + side.dx, base.dy + side.dy)
        ..lineTo(base.dx - side.dx, base.dy - side.dy)
        ..close();
      canvas.drawPath(
          path,
          Paint()
            ..color = on
                ? Colors.white
                : accent.withOpacity(dark ? 0.85 : 0.75));
    }

    arrow(const Offset(0, -1), pressed == 0);
    arrow(const Offset(0, 1), pressed == 1);
    arrow(const Offset(-1, 0), pressed == 2);
    arrow(const Offset(1, 0), pressed == 3);

    // 中键
    final cr = s * 0.15;
    canvas.drawCircle(
        center,
        cr,
        Paint()..color = accent.withOpacity(pressed == 4 ? 0.5 : 0.16));
    canvas.drawCircle(
        center,
        cr,
        Paint()
          ..color = accent.withOpacity(0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6);
    canvas.drawCircle(
        center,
        cr * 0.42,
        Paint()
          ..color = pressed == 4
              ? Colors.white
              : accent.withOpacity(0.85));
  }

  @override
  bool shouldRepaint(covariant _DpadPainter oldDelegate) =>
      oldDelegate.accent != accent ||
      oldDelegate.pressed != pressed ||
      oldDelegate.dark != dark;
}

// ---------------- 文本 / 状态（支持多主题拼接） ----------------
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
    final t = w.topic.trim();
    final hasTopic = t.isNotEmpty;
    final selfVal = hasTopic
        ? extractValue(store.latest[t] ?? '', w.jsonPath)
        : '';

    String display;
    int color;
    if (hasTopic && w.rules.isNotEmpty) {
      final r = applyRules(w.rules, selfVal, w.text);
      display = r.text;
      color = r.color;
    } else if (w.text.trim().isEmpty) {
      display = hasTopic ? selfVal : w.title;
      color = 0;
    } else {
      // 多数据拼接：{v} / {主题} / {主题:json路径} / {v.2}
      display = renderTemplate(w.text, store.latest, self: selfVal);
      color = 0;
    }
    if (display.isEmpty) display = w.title;

    final c = color == 0 ? (hasTopic ? cs.onSurface : accent) : Color(color);
    final align = w.align == 0
        ? TextAlign.left
        : w.align == 2
            ? TextAlign.right
            : TextAlign.center;
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      alignment: w.align == 0
          ? Alignment.centerLeft
          : w.align == 2
              ? Alignment.centerRight
              : Alignment.center,
      child: Text(
        display,
        textAlign: align,
        style: TextStyle(
            fontSize: w.fontSize.clamp(9.0, 48.0),
            fontWeight: FontWeight.w600,
            height: 1.25,
            color: c),
        maxLines: h < 46 ? 1 : (h < 80 ? 2 : 4),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// ---------------- 仪表盘（指针式，车速表） ----------------
class _GaugeBody extends StatelessWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _GaugeBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final t = w.topic.trim();
    final raw = t.isEmpty ? '' : store.latest[t] ?? '';
    var v = raw.isEmpty ? null : parseDouble(raw, w.jsonPath);
    if (v == null && t.isNotEmpty) {
      final hist = store.seriesPoints(t, w.jsonPath);
      if (hist.isNotEmpty) v = hist.last.v;
    }
    final lo = w.min;
    final hi = w.max <= w.min ? w.min + 1 : w.max;
    final val = v == null ? lo : v.clamp(lo, hi);
    final warn = w.warnAt > 0 ? w.warnAt : lo + (hi - lo) * 0.8;

    final gauge = LayoutBuilder(builder: (context, box) {
      return CustomPaint(
        size: Size(box.maxWidth, box.maxHeight),
        painter: _GaugePainter(
          value: val,
          known: v != null,
          min: lo,
          max: hi,
          warn: warn,
          unit: w.unit,
          decimals: w.decimals,
          color: accent,
          onSurface: cs.onSurface,
          dark: dark,
          compact: h < 90,
        ),
      );
    });

    if (h < 70) {
      return Padding(padding: const EdgeInsets.all(2), child: gauge);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      child: Column(
        children: [
          Row(children: [
            Icon(iconFor(w), size: 12, color: accent),
            const SizedBox(width: 4),
            Expanded(
                child: _title(w.title, accent, size: titlePx(w, 10))),
          ]),
          Expanded(child: gauge),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final bool known;
  final double min;
  final double max;
  final double warn;
  final String unit;
  final int decimals;
  final Color color;
  final Color onSurface;
  final bool dark;
  final bool compact;

  const _GaugePainter({
    required this.value,
    required this.known,
    required this.min,
    required this.max,
    required this.warn,
    required this.unit,
    required this.decimals,
    required this.color,
    required this.onSurface,
    required this.dark,
    required this.compact,
  });

  static const double _startDeg = 150;
  static const double _sweepDeg = 240;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 24 || size.height < 24) return;
    final r = math.min(size.width / 2 - 4, size.height * 0.52 - 2);
    if (r < 8) return;
    final c = Offset(size.width / 2, size.height * 0.60);
    final rect = Rect.fromCircle(center: c, radius: r);
    final frac = ((value - min) / (max - min)).clamp(0.0, 1.0);
    final wArc = math.max(3.0, r * 0.13);

    // 底弧
    canvas.drawArc(
      rect,
      _rad(_startDeg),
      _rad(_sweepDeg),
      false,
      Paint()
        ..color = onSurface.withOpacity(0.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = wArc
        ..strokeCap = StrokeCap.round,
    );
    // 红区（warn → max）
    final fWarn = ((warn - min) / (max - min)).clamp(0.0, 1.0);
    if (fWarn < 1) {
      canvas.drawArc(
        rect,
        _rad(_startDeg + _sweepDeg * fWarn),
        _rad(_sweepDeg * (1 - fWarn)),
        false,
        Paint()
          ..color = const Color(0xFFEF5350).withOpacity(0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = wArc * 0.55
          ..strokeCap = StrokeCap.round,
      );
    }
    // 当前值弧
    final over = value >= warn;
    canvas.drawArc(
      rect,
      _rad(_startDeg),
      _rad(_sweepDeg * frac),
      false,
      Paint()
        ..color = over ? const Color(0xFFFF5252) : color
        ..style = PaintingStyle.stroke
        ..strokeWidth = wArc
        ..strokeCap = StrokeCap.round,
    );

    // 刻度
    final ticks = compact ? 5 : 11;
    for (int i = 0; i < ticks; i++) {
      final f = i / (ticks - 1);
      final a = _rad(_startDeg + _sweepDeg * f);
      final outer = r - wArc * 0.75;
      final inner = outer - r * (i % 2 == 0 ? 0.14 : 0.08);
      canvas.drawLine(
        c + Offset(math.cos(a) * inner, math.sin(a) * inner),
        c + Offset(math.cos(a) * outer, math.sin(a) * outer),
        Paint()
          ..color = onSurface.withOpacity(i % 2 == 0 ? 0.55 : 0.25)
          ..strokeWidth = i % 2 == 0 ? 1.6 : 1.0
          ..strokeCap = StrokeCap.round,
      );
      if (!compact && i % 2 == 0) {
        final tv = min + (max - min) * f;
        final tp = TextPainter(
          text: TextSpan(
              text: fmtAxisNum(tv, 0),
              style: TextStyle(
                  fontSize: math.max(6.5, r * 0.14),
                  color: onSurface.withOpacity(0.55))),
          textDirection: TextDirection.ltr,
        )..layout();
        final np = c + Offset(math.cos(a) * (inner - r * 0.18),
            math.sin(a) * (inner - r * 0.18));
        tp.paint(canvas, Offset(np.dx - tp.width / 2, np.dy - tp.height / 2));
      }
    }

    // 指针
    final a = _rad(_startDeg + _sweepDeg * frac);
    final tipLen = r * 0.72;
    final tip = c + Offset(math.cos(a) * tipLen, math.sin(a) * tipLen);
    final back = c - Offset(math.cos(a) * r * 0.16, math.sin(a) * r * 0.16);
    if (known) {
      canvas.drawLine(
        back,
        tip,
        Paint()
          ..color = over ? const Color(0xFFFF5252) : color
          ..strokeWidth = math.max(2.0, r * 0.055)
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.drawCircle(
        c, math.max(3.0, r * 0.09), Paint()..color = color.withOpacity(0.9));
    canvas.drawCircle(
        c,
        math.max(3.0, r * 0.09),
        Paint()
          ..color = Colors.white.withOpacity(0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    // 中间数值：画在表盘内部的上方（原来放在圆心下方，占空间又挡住指针）
    final txt = known ? value.toStringAsFixed(decimals) : '--';
    final tp = TextPainter(
      text: TextSpan(
        text: txt,
        style: TextStyle(
          fontSize: math.max(11, r * (compact ? 0.40 : 0.36)),
          fontWeight: FontWeight.bold,
          color: known ? onSurface : onSurface.withOpacity(0.35),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final valueTop = c.dy - r * 0.62;
    tp.paint(canvas, Offset(c.dx - tp.width / 2, valueTop));
    if (unit.isNotEmpty && r > 24) {
      final up = TextPainter(
        text: TextSpan(
            text: unit,
            style: TextStyle(
                fontSize: math.max(7, r * 0.14),
                color: onSurface.withOpacity(0.5))),
        textDirection: TextDirection.ltr,
      )..layout();
      up.paint(canvas,
          Offset(c.dx - up.width / 2, valueTop + tp.height * 0.92));
    }
  }

  double _rad(double deg) => deg * math.pi / 180;

  @override
  bool shouldRepaint(covariant _GaugePainter o) =>
      o.value != value ||
      o.known != known ||
      o.min != min ||
      o.max != max ||
      o.color != color ||
      o.unit != unit ||
      o.dark != dark ||
      o.compact != compact;
}

// ---------------- 摄像头（MJPEG 流） ----------------
class _CameraBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _CameraBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  State<_CameraBody> createState() => _CameraBodyState();
}

class _CameraBodyState extends State<_CameraBody> {
  StreamSubscription<Uint8List>? _sub;
  Uint8List? _frame;
  String _err = '';
  String _state = '待机';
  int _fps = 0;
  int _count = 0;
  Timer? _fpsTimer;
  Timer? _retry;
  bool _want = false;

  @override
  void dispose() {
    _stop();
    _fpsTimer?.cancel();
    _retry?.cancel();
    super.dispose();
  }

  void _sync(bool active) {
    if (active == _want) return;
    _want = active;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_want) {
        _start();
      } else {
        _stop();
        if (mounted) setState(() => _state = '已暂停');
      }
    });
  }

  Future<void> _start() async {
    _stop();
    final url = widget.w.url.trim();
    if (url.isEmpty) {
      if (mounted) setState(() => _state = '未填地址');
      return;
    }
    if (!url.startsWith('http')) {
      if (mounted) setState(() => _state = '地址要以 http 开头');
      return;
    }
    if (mounted) {
      setState(() {
        _err = '';
        _state = '连接中…';
      });
    }
    _fpsTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _fps = _count;
        _count = 0;
      });
    });
    try {
      final s = mjpegFrames(url);
      _sub = s.listen(
        (f) {
          _count++;
          if (mounted) {
            setState(() {
              _frame = f;
              _err = '';
              _state = '在线';
            });
          }
        },
        onError: (e) {
          if (!mounted) return;
          setState(() {
            _err = '$e';
            _state = '断开，3 秒后重试';
          });
          _scheduleRetry();
        },
        cancelOnError: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = '$e';
        _state = '连接失败';
      });
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 3), () {
      if (_want && mounted) _start();
    });
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final editing = widget.store.editing;
    _sync(!editing && widget.w.url.trim().isNotEmpty);

    final frame = _frame;
    final content = frame == null
        ? Container(
            color: Colors.black,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                    _err.isEmpty
                        ? Icons.videocam_outlined
                        : Icons.videocam_off_outlined,
                    size: widget.h < 80 ? 16 : 22,
                    color: Colors.white54),
                if (widget.h > 70) ...[
                  const SizedBox(height: 4),
                  Text(
                    _err.isEmpty
                        ? '$_state\n${widget.w.url}'
                        : '$_state\n$_err',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(fontSize: 9, color: Colors.white54),
                  ),
                ],
              ],
            ),
          )
        : Image.memory(frame,
            gaplessPlayback: true,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity);

    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        // 顶部信息条
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
              color: Colors.black.withOpacity(0.35),
              child: Row(
                children: [
                  Icon(Icons.videocam, size: 11, color: widget.accent),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(widget.w.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: titlePx(widget.w, 10),
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                  ),
                  if (widget.h > 60)
                    Text(
                      _frame == null ? _state : '${_fps}fps',
                      style: const TextStyle(
                          fontSize: 9, color: Colors.white70),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (editing)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              color: cs.primary.withOpacity(0.55),
              padding: const EdgeInsets.symmetric(vertical: 2),
              alignment: Alignment.center,
              child: const Text('编辑中：画面已暂停',
                  style: TextStyle(fontSize: 9, color: Colors.white)),
            ),
          ),
      ],
    );
  }
}

// ---------------- 调试台（日志 + 手动发布） ----------------
class _ConsoleBody extends StatefulWidget {
  final PanelWidget w;
  final AppStore store;
  final Color accent;
  final double h;
  const _ConsoleBody(
      {required this.w,
      required this.store,
      required this.accent,
      required this.h});
  @override
  State<_ConsoleBody> createState() => _ConsoleBodyState();
}

class _ConsoleBodyState extends State<_ConsoleBody> {
  late TextEditingController _topic;
  late TextEditingController _payload;
  late TextEditingController _filter;
  bool _showFilter = false;

  @override
  void initState() {
    super.initState();
    _topic = TextEditingController(text: widget.w.pubTopic);
    _payload = TextEditingController(text: widget.w.payload);
    _filter = TextEditingController(text: widget.w.filter);
    _showFilter = widget.w.filter.trim().isNotEmpty;
  }

  @override
  void dispose() {
    _topic.dispose();
    _payload.dispose();
    _filter.dispose();
    super.dispose();
  }

  /// 按时清理日志（原来在全屏调试页里，现在收进控件）
  Future<void> _clearSheet(BuildContext context) async {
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
                  if (e.d == null) {
                    widget.store.clearLogs();
                  } else {
                    widget.store.clearLogsBefore(e.d!);
                  }
                  if (mounted) setState(() {});
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final w = widget.w;
    final h = widget.h;
    final logs = widget.store.logsFor(_filter.text).reversed.take(80).toList();
    final canFilter = h > 96;
    final inlineFilter = canFilter && _showFilter && h > 150;
    final showPub = h > 118;
    final tiny = h < 46;
    return Padding(
      padding: EdgeInsets.fromLTRB(7, tiny ? 3 : 5, 7, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!tiny)
            Row(children: [
              Icon(iconFor(w), size: 12, color: widget.accent),
              const SizedBox(width: 4),
              Expanded(
                  child: _title(w.title, widget.accent, size: titlePx(w, 10))),
              if (canFilter)
                GestureDetector(
                  onTap: () {
                    setState(() => _showFilter = !_showFilter);
                    if (!_showFilter) {
                      _filter.clear();
                      w.filter = '';
                      widget.store.applyWidgetChange();
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Icon(
                      _showFilter ? Icons.filter_alt : Icons.filter_alt_outlined,
                      size: 13,
                      color: _showFilter
                          ? widget.accent
                          : cs.onSurface.withOpacity(0.5),
                    ),
                  ),
                ),
              GestureDetector(
                onTap: () => _clearSheet(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Icon(Icons.delete_outline,
                      size: 14, color: cs.onSurface.withOpacity(0.55)),
                ),
              ),
            ]),
          if (inlineFilter) ...[
            const SizedBox(height: 2),
            SizedBox(
              height: 24,
              child: TextField(
                controller: _filter,
                onChanged: (_) => setState(() {}),
                onSubmitted: (v) {
                  w.filter = v.trim();
                  widget.store.applyWidgetChange();
                },
                style: const TextStyle(fontSize: 10),
                decoration: const InputDecoration(
                  hintText: '过滤主题 / 内容',
                  hintStyle: TextStyle(fontSize: 10),
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  prefixIcon: Icon(Icons.search, size: 12),
                  prefixIconConstraints:
                      BoxConstraints(minWidth: 22, minHeight: 20),
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
          const SizedBox(height: 3),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: cs.surface.withOpacity(0.55),
                borderRadius: BorderRadius.circular(6),
              ),
              child: logs.isEmpty
                  ? Center(
                      child: Text('暂无消息',
                          style: TextStyle(
                              fontSize: 9,
                              color: cs.onSurface.withOpacity(0.4))))
                  : ListView.builder(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      itemCount: logs.length,
                      itemBuilder: (_, i) {
                        final e = logs[i];
                        final c = e.dir == 'in'
                            ? const Color(0xFF66BB6A)
                            : e.dir == 'out'
                                ? const Color(0xFF42A5F5)
                                : const Color(0xFFFFA726);
                        return RichText(
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(
                                fontFamily: 'monospace', fontSize: 8.5),
                            children: [
                              TextSpan(
                                  text: '${fmtTime(e.ts)} ',
                                  style: TextStyle(
                                      color: cs.onSurface.withOpacity(0.4))),
                              TextSpan(
                                  text: e.dir.toUpperCase(),
                                  style: TextStyle(
                                      color: c, fontWeight: FontWeight.bold)),
                              TextSpan(
                                  text: ' ${e.topic} ${e.payload}',
                                  style: TextStyle(color: cs.onSurface)),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
          if (showPub) ...[
            const SizedBox(height: 3),
            Row(children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 26,
                  child: TextField(
                    controller: _topic,
                    style: const TextStyle(fontSize: 10),
                    decoration: const InputDecoration(
                        hintText: '主题',
                        isDense: true,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        border: OutlineInputBorder()),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 26,
                  child: TextField(
                    controller: _payload,
                    style: const TextStyle(fontSize: 10),
                    decoration: const InputDecoration(
                        hintText: '内容',
                        isDense: true,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                        border: OutlineInputBorder()),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SizedBox(
                height: 26,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: 10)),
                  onPressed: widget.store.editing
                      ? null
                      : () => widget.store.publish(
                          _topic.text.trim(), _payload.text,
                          op: '调试台发送'),
                  child: const Text('发送'),
                ),
              ),
            ]),
          ],
        ],
      ),
    );
  }
}
