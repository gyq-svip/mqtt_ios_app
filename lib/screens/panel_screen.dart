// 主面板：多页面切换 + 网格/自由画布双模式 + 拖拽摆放 + 缩放 + 对齐参考线
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import '../widgets/panel_card.dart';
import 'edit_widget_screen.dart';

const double kDesignWidth = 360;

class PanelScreen extends StatefulWidget {
  const PanelScreen({super.key});

  @override
  State<PanelScreen> createState() => _PanelScreenState();
}

class _PanelScreenState extends State<PanelScreen> {
  // 自由画布拖动时的临时状态
  int? _dragIndex;
  double? _guideX;
  double? _guideY;
  bool _resizing = false;

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    if (store.pages.isEmpty) return const SizedBox.shrink();
    final page = store.page;
    return Scaffold(
      body: Column(
        children: [
          _pageBar(context, store),
          Expanded(
            child: page.layout == PanelLayout.grid
                ? _gridView(context, store, page)
                : _freeView(context, store, page),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context, store),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('添加控件'),
      ),
    );
  }

  void _add(BuildContext context, AppStore store) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('选择控件类型',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text('每个控件都能绑定任意 MQTT 主题和参数',
                  style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.6))),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in PanelWidgetType.values)
                    SizedBox(
                      width: 102,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 9),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11)),
                        ),
                        icon: Icon(_iconForType(t), size: 16),
                        label: Text(widgetTypeName(t),
                            style: const TextStyle(fontSize: 10)),
                        onPressed: () {
                          Navigator.pop(context);
                          final free =
                              store.page.layout == PanelLayout.free;
                          final w = PanelWidget(
                            id: 'w${DateTime.now().microsecondsSinceEpoch}',
                            type: t,
                            span: (t == PanelWidgetType.chart ||
                                    t == PanelWidgetType.log ||
                                    t == PanelWidgetType.group ||
                                    t == PanelWidgetType.joystick)
                                ? 2
                                : 1,
                            heightLevel: t == PanelWidgetType.group ? 0 : 2,
                            w: (t == PanelWidgetType.chart ||
                                    t == PanelWidgetType.log ||
                                    t == PanelWidgetType.joystick)
                                ? 336
                                : 104,
                            h: (t == PanelWidgetType.chart ||
                                    t == PanelWidgetType.log ||
                                    t == PanelWidgetType.joystick)
                                ? 170
                                : 64,
                            x: 12,
                            y: 12,
                          );
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditWidgetScreen(null,
                                  initialType: t, initial: w, freeMode: free),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForType(PanelWidgetType t) {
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
      case PanelWidgetType.text:
        return Icons.text_fields;
    }
  }

  // ---------------- 页面标签栏 ----------------
  Widget _pageBar(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 44,
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: store.pages.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final sel = i == store.currentPage;
                return GestureDetector(
                  onLongPress: () => _pageMenu(context, store, i),
                  child: ChoiceChip(
                    label: Text(store.pages[i].name,
                        style: const TextStyle(fontSize: 12)),
                    selected: sel,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => store.switchPage(i),
                  ),
                );
              },
            ),
          ),
          IconButton(
            tooltip: '添加新页面',
            icon: Icon(Icons.add, size: 19, color: cs.primary),
            onPressed: () => _addPage(context, store),
          ),
          IconButton(
            tooltip: '页面设置',
            icon: Icon(Icons.more_horiz, size: 19, color: cs.primary),
            onPressed: () => _pageMenu(context, store, store.currentPage),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Future<void> _addPage(BuildContext context, AppStore store) async {
    final name = TextEditingController(text: '新页面');
    var layout = PanelLayout.free;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('添加页面'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                    labelText: '页面名称（如：红外遥控器）', isDense: true),
              ),
              const SizedBox(height: 14),
              const Align(
                  alignment: Alignment.centerLeft,
                  child: Text('布局方式', style: TextStyle(fontSize: 12))),
              const SizedBox(height: 6),
              Row(children: [
                ChoiceChip(
                  label: const Text('自由画布'),
                  selected: layout == PanelLayout.free,
                  onSelected: (_) =>
                      setS(() => layout = PanelLayout.free),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('自动网格'),
                  selected: layout == PanelLayout.grid,
                  onSelected: (_) =>
                      setS(() => layout = PanelLayout.grid),
                ),
              ]),
              const SizedBox(height: 8),
              Text(
                layout == PanelLayout.free
                    ? '控件可任意拖动摆放、自定义大小，适合遥控器面板'
                    : '控件自动整齐排列，适合传感器面板',
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(ctx).colorScheme.onSurface.withOpacity(0.6)),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('取消')),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('创建')),
          ],
        ),
      ),
    );
    if (ok == true) {
      store.addPage(name.text.trim().isEmpty ? '新页面' : name.text.trim(), layout);
    }
    name.dispose();
  }

  Future<void> _pageMenu(BuildContext context, AppStore store, int i) async {
    final page = store.pages[i];
    final rename = TextEditingController(text: page.name);
    final height = TextEditingController(
        text: page.canvasHeight.toStringAsFixed(0));
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('页面设置 · ${page.name}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              TextField(
                controller: rename,
                decoration: const InputDecoration(
                    labelText: '页面名称', isDense: true),
                onSubmitted: (v) => store.renamePage(i, v),
              ),
              const SizedBox(height: 12),
              const Text('布局方式', style: TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              Row(children: [
                ChoiceChip(
                    label: const Text('自由画布'),
                    selected: page.layout == PanelLayout.free,
                    onSelected: (_) {
                      store.setPageLayout(i, PanelLayout.free);
                      setS(() {});
                    }),
                const SizedBox(width: 8),
                ChoiceChip(
                    label: const Text('自动网格'),
                    selected: page.layout == PanelLayout.grid,
                    onSelected: (_) {
                      store.setPageLayout(i, PanelLayout.grid);
                      setS(() {});
                    }),
              ]),
              if (page.layout == PanelLayout.free) ...[
                const SizedBox(height: 10),
                SwitchListTile(
                  title: const Text('拖动时吸附对齐',
                      style: TextStyle(fontSize: 13)),
                  subtitle: const Text('关掉可完全自由摆放，不对齐',
                      style: TextStyle(fontSize: 10)),
                  value: page.snap,
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) {
                    store.setPageSnap(i, v);
                    setS(() {});
                  },
                ),
                TextField(
                  controller: height,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: '画布高度', isDense: true),
                  onSubmitted: (v) => store.setCanvasHeight(
                      i, double.tryParse(v) ?? 900),
                ),
              ],
              const SizedBox(height: 14),
              Row(children: [
                if (store.pages.length > 1)
                  TextButton.icon(
                    onPressed: () {
                      store.removePage(i);
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.delete_outline,
                        size: 17, color: Colors.red),
                    label: const Text('删除页面',
                        style: TextStyle(color: Colors.red)),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: () {
                    store.renamePage(i, rename.text.trim());
                    if (page.layout == PanelLayout.free) {
                      store.setCanvasHeight(
                          i, double.tryParse(height.text) ?? 900);
                    }
                    Navigator.pop(context);
                  },
                  child: const Text('完成'),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
    rename.dispose();
    height.dispose();
  }

  // ---------------- 网格模式 ----------------
  Widget _gridView(BuildContext context, AppStore store, PanelPage page) {
    return LayoutBuilder(builder: (context, box) {
      const pad = 10.0;
      const gap = 9.0;
      final full = box.maxWidth - pad * 2;
      final half = (full - gap) / 2;
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(pad, 4, pad, 80),
        child: page.widgets.isEmpty
            ? _emptyHint(context)
            : Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (int i = 0; i < page.widgets.length; i++)
                    DragTarget<int>(
                      onWillAcceptWithDetails: (d) => d.data != i,
                      onAcceptWithDetails: (d) => store.moveWidget(d.data, i),
                      builder: (context, candidate, rejected) {
                        final w = page.widgets[i];
                        final width = w.span == 2 ? full : half;
                        final height = w.type == PanelWidgetType.chart ||
                                w.type == PanelWidgetType.log ||
                                w.type == PanelWidgetType.joystick
                            ? w.gridHeight() + 60
                            : w.gridHeight();
                        return Container(
                          width: width,
                          height: height,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: candidate.isNotEmpty
                                ? Border.all(
                                    color: Theme.of(context).colorScheme.primary,
                                    width: 2)
                                : null,
                          ),
                          child: PanelCard(
                            w: w,
                            index: i,
                            height: height,
                            onEdit: () => _edit(context, w),
                            onDelete: () => _confirmDelete(context, store, w),
                          ),
                        );
                      },
                    ),
                ],
              ),
      );
    });
  }

  // ---------------- 自由画布模式 ----------------
  Widget _freeView(BuildContext context, AppStore store, PanelPage page) {
    return LayoutBuilder(builder: (context, box) {
      final scale = (box.maxWidth - 16) / kDesignWidth;
      final canvasH = page.canvasHeight * scale + 40;
      return SingleChildScrollView(
        child: Center(
          child: SizedBox(
            width: kDesignWidth * scale,
            height: canvasH,
            child: Stack(
              children: [
                // 网格背景（编辑模式 + 开启吸附时显示）
                if (store.editing && page.snap)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GridPainter(
                        step: page.grid * scale,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withOpacity(0.06),
                      ),
                    ),
                  ),
                // 对齐参考线
                if (_guideX != null)
                  Positioned(
                    left: _guideX! * scale,
                    top: 0,
                    bottom: 0,
                    child: Container(width: 1, color: Colors.amber),
                  ),
                if (_guideY != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: _guideY! * scale,
                    child: Container(height: 1, color: Colors.amber),
                  ),
                for (int i = 0; i < page.widgets.length; i++)
                  _freeSlot(context, store, page, i, scale),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _freeSlot(BuildContext context, AppStore store, PanelPage page,
      int i, double scale) {
    final w = page.widgets[i];
    final left = w.x * scale;
    final top = w.y * scale;
    final width = w.w * scale;
    final height = w.h * scale;
    final editing = store.editing;
    final selected = _dragIndex == i;

    Widget card = PanelCard(
      w: w,
      index: i,
      height: height,
      freeMode: true,
      onEdit: () => _edit(context, w),
      onDelete: () => _confirmDelete(context, store, w),
    );

    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: editing
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) {
                _dragIndex = i;
                _guideX = null;
                _guideY = null;
                setState(() {});
              },
              onPanUpdate: (d) {
                if (_resizing) return;
                var nx = w.x + d.delta.dx / scale;
                var ny = w.y + d.delta.dy / scale;
                // 对齐参考线：靠近其它控件边缘/中心时吸附
                double? gx;
                double? gy;
                for (int j = 0; j < page.widgets.length; j++) {
                  if (j == i) continue;
                  final o = page.widgets[j];
                  for (final v in [o.x, o.x + o.w / 2, o.x + o.w]) {
                    for (final mine in [nx, nx + w.w / 2, nx + w.w]) {
                      if ((mine - v).abs() < 5) {
                        nx += v - mine;
                        gx = v;
                        break;
                      }
                    }
                  }
                  for (final v in [o.y, o.y + o.h / 2, o.y + o.h]) {
                    for (final mine in [ny, ny + hCenter(w), ny + w.h]) {
                      if ((mine - v).abs() < 5) {
                        ny += v - mine;
                        gy = v;
                        break;
                      }
                    }
                  }
                }
                if (!page.snap) {
                  gx = null;
                  gy = null;
                }
                store.setWidgetRect(w, nx, ny);
                _guideX = gx;
                _guideY = gy;
                setState(() {});
              },
              onPanEnd: (_) {
                if (!_resizing) {
                  var x = w.x;
                  var y = w.y;
                  if (page.snap) {
                    x = (x / page.grid).round() * page.grid;
                    y = (y / page.grid).round() * page.grid;
                  }
                  store.setWidgetRect(w, x.clamp(0, kDesignWidth - 20),
                      y.clamp(0, page.canvasHeight - 20),
                      persist: true);
                }
                _dragIndex = null;
                _guideX = null;
                _guideY = null;
                setState(() {});
              },
              child: Stack(
                children: [
                  card,
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (_) {
                        _resizing = true;
                        _dragIndex = i;
                      },
                      onPanUpdate: (d) {
                        store.setWidgetSize(
                            w, w.w + d.delta.dx / scale, w.h + d.delta.dy / scale);
                      },
                      onPanEnd: (_) {
                        _resizing = false;
                        _dragIndex = null;
                        store.setWidgetSize(w, w.w, w.h, persist: true);
                      },
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(8),
                            bottomRight: Radius.circular(14),
                          ),
                        ),
                        child: const Icon(Icons.open_in_full,
                            size: 12, color: Colors.white),
                      ),
                    ),
                  ),
                  if (selected)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            border: Border.all(
                                color: Theme.of(context).colorScheme.primary,
                                width: 2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            )
          : card,
    );
  }

  double hCenter(PanelWidget w) => w.h / 2;

  Widget _emptyHint(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Center(
          child: Column(children: [
            Icon(Icons.dashboard_customize_outlined,
                size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            const Text('这个页面是空的，点右下角添加控件',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            Text('自由画布模式下可随意拖动摆放、拉右下角改大小',
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(0.55))),
          ]),
        ),
      );

  void _edit(BuildContext context, PanelWidget w) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => EditWidgetScreen(w)),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, AppStore store, PanelWidget w) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除控件'),
        content: Text('确定删除「${w.title}」？'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('删除')),
        ],
      ),
    );
    if (ok == true) store.removeWidget(w);
  }
}

class _GridPainter extends CustomPainter {
  final double step;
  final Color color;
  const _GridPainter({required this.step, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (step < 2) return;
    final p = Paint()
      ..color = color
      ..strokeWidth = 0.5;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.step != step || oldDelegate.color != color;
}
