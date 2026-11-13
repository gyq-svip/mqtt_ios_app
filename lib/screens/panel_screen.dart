// 主面板：多页面切换 + 网格/自由画布双模式 + 按住控件任意位置拖动 + 对齐吸附 + 缩放
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import '../widget_library.dart';
import '../widgets/panel_card.dart';
import 'edit_widget_screen.dart';

class PanelScreen extends StatefulWidget {
  const PanelScreen({super.key});

  @override
  State<PanelScreen> createState() => _PanelScreenState();
}

class _PanelScreenState extends State<PanelScreen> {
  final ScrollController _canvasScroll = ScrollController();

  String? _selId; // 选中的控件
  String? _dragId; // 正在拖动的控件 id
  String? _resizeId; // 正在缩放的控件 id
  int _pointers = 0; // 当前按在画布上的手指数（归零即重置手势状态）
  Rect? _origin; // 手势开始时控件的矩形（避免逐帧累加导致漂移）
  Offset _moved = Offset.zero; // 手势累计位移（屏幕像素）
  double? _guideX; // 对齐参考线（设计坐标）
  double? _guideY;

  /// 有没有手势正在进行（拖动/缩放）
  bool get _gestureBusy => _dragId != null || _resizeId != null;

  void _resetGesture() {
    _dragId = null;
    _resizeId = null;
    _origin = null;
    _moved = Offset.zero;
    _guideX = null;
    _guideY = null;
  }

  PanelWidget? _byId(PanelPage page, String? id) {
    if (id == null) return null;
    for (final w in page.widgets) {
      if (w.id == id) return w;
    }
    return null;
  }

  @override
  void dispose() {
    _canvasScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    if (store.pages.isEmpty) return const SizedBox.shrink();
    final page = store.page;
    final editing = store.editing;
    Widget body = Column(
      children: [
        _pageBar(context, store),
        if (editing && page.layout == PanelLayout.free) _editHint(context),
        Expanded(
          child: Padding(
            // 编辑时底部悬浮控件库占 92px，给内容留出来，别把最后一排挡住
            padding: EdgeInsets.only(bottom: editing ? 92 : 0),
            child: page.layout == PanelLayout.grid
                ? _gridView(context, store, page)
                : _freeView(context, store, page),
          ),
        ),
      ],
    );
    // 非编辑模式下左右滑动切换页面（滑杆/摇杆自己会吃掉横向手势，不冲突）
    if (!editing && store.swipePages && store.pages.length > 1) {
      body = GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onHorizontalDragEnd: (d) {
          final v = d.primaryVelocity ?? 0;
          if (v.abs() < 220) return;
          _swipePage(store, v < 0 ? 1 : -1);
        },
        child: body,
      );
    }
    return Scaffold(
      body: Stack(
        children: [
          body,
          if (editing)
            Positioned(left: 0, right: 0, bottom: 0, child: _dock(context, store)),
        ],
      ),
    );
  }

  /// 按显示顺序切上/下一页（跳过分类分组的影响）
  void _swipePage(AppStore store, int dir) {
    final order = displayedOrder(store.pages);
    final pos = order.indexOf(store.currentPage);
    if (pos < 0) return;
    final next = pos + dir;
    if (next < 0 || next >= order.length) return;
    store.haptic();
    store.switchPage(order[next]);
  }

  // ---------------- 底部悬浮控件库（只在编辑模式出现） ----------------
  Widget _dock(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.only(bottom: bottomInset + 4),
      decoration: BoxDecoration(
        color: cs.surface.withOpacity(0.97),
        border: Border(top: BorderSide(color: cs.outline.withOpacity(0.25))),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 10, offset: Offset(0, -2))
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 66,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: PanelWidgetType.values.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 4),
              itemBuilder: (_, i) {
                if (i == PanelWidgetType.values.length) {
                  // 末尾：新建页面
                  return _dockItem(
                    context,
                    icon: Icons.add_box_outlined,
                    label: '新页面',
                    color: cs.primary,
                    onTap: () => _addPage(context, store),
                  );
                }
                final t = PanelWidgetType.values[i];
                return _dockItem(
                  context,
                  icon: iconForType(t),
                  label: widgetTypeName(t),
                  color: cs.onSurface.withOpacity(0.85),
                  onTap: () => _quickAdd(context, store, t),
                  onLongPress: () => _quickAdd(context, store, t, edit: true),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _dockItem(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 56,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: cs.primary.withOpacity(0.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 18, color: color),
            ),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 9, color: cs.onSurface.withOpacity(0.75))),
          ],
        ),
      ),
    );
  }

  /// 点底部图标直接加一个带示例参数的控件；长按先打开参数编辑
  void _quickAdd(BuildContext context, AppStore store, PanelWidgetType t,
      {bool edit = false}) {
    final id = 'w${DateTime.now().microsecondsSinceEpoch}';
    final w = sampleWidget(t, id);
    if (store.page.layout == PanelLayout.free) {
      var ny = 12.0;
      for (final o in store.page.widgets) {
        final b = o.y + o.h + 8;
        if (b > ny) ny = b;
      }
      w.x = ((kDesignWidth - w.w) / 2).clamp(0.0, kDesignWidth - w.w).toDouble();
      w.y = ny;
    }
    if (edit) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => EditWidgetScreen(null,
              initialType: t,
              initial: w,
              freeMode: store.page.layout == PanelLayout.free),
        ),
      );
      return;
    }
    store.addWidget(w);
    setState(() => _selId = w.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(milliseconds: 1400),
        content: Text('已添加「${widgetTypeName(t)}」· 长按底部图标可先改参数'),
      ));
  }

  Widget _editHint(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Text(
        '编辑模式：拖控件任意位置移动 · 右下角方块改大小 · 底部选控件添加 · 高度自动贴合内容',
        style: TextStyle(fontSize: 10, color: cs.primary.withOpacity(0.85)),
      ),
    );
  }

  // ---------------- 页面标签栏 ----------------
  Widget _pageBar(BuildContext context, AppStore store) {
    final cs = Theme.of(context).colorScheme;
    final page = store.page;
    final freeMode = page.layout == PanelLayout.free;
    final order = displayedOrder(store.pages);

    // 按分类分组：未分类排最前，其余按出现顺序，每组前面一个小标签
    final items = <Widget>[];
    String prevCat = '\u0000';
    for (final i in order) {
      final cat = store.pages[i].cat.trim();
      if (cat != prevCat) {
        if (cat.isNotEmpty) {
          items.add(Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: cs.primary.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.folder_open, size: 10, color: cs.primary),
                const SizedBox(width: 3),
                Text(cat,
                    style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        color: cs.primary)),
              ]),
            ),
          ));
        }
        prevCat = cat;
      }
      final sel = i == store.currentPage;
      items.add(GestureDetector(
        onLongPress: () => _pageMenu(context, store, i),
        child: ChoiceChip(
          label: Text(store.pages[i].name,
              style: const TextStyle(fontSize: 12)),
          selected: sel,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => store.switchPage(i),
        ),
      ));
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.only(left: 10),
      child: Row(
        children: [
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) => Center(child: items[i]),
            ),
          ),
          IconButton(
            tooltip: '添加新页面',
            icon: Icon(Icons.add, size: 19, color: cs.primary),
            onPressed: () => _addPage(context, store),
          ),
          // 一键切换当前页布局：网格 ⇄ 自由画布（切到自由画布会自动排一遍，可任意拖动）
          IconButton(
            tooltip: freeMode ? '切换为自动网格' : '切换为自由画布（可任意拖动）',
            icon: Icon(
              freeMode ? Icons.dashboard_outlined : Icons.dashboard_customize,
              size: 19,
              color: cs.primary,
            ),
            onPressed: () {
              final to = freeMode ? PanelLayout.grid : PanelLayout.free;
              store.setPageLayout(store.currentPage, to);
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                duration: const Duration(seconds: 2),
                content: Text(to == PanelLayout.free
                    ? '已切换为自由画布：开编辑模式后可拖到任意位置、拖右下角改大小'
                    : '已切换为自动网格：控件自动排列'),
              ));
            },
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
    final catCtl = TextEditingController();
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
                    labelText: '页面名称（如：客厅 / 红外遥控器）', isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catCtl,
                decoration: const InputDecoration(
                    labelText: '分类 / 房间（可留空）',
                    hintText: '客厅 / 灯类 / 传感器',
                    isDense: true),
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
                  onSelected: (_) => setS(() => layout = PanelLayout.free),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('自动网格'),
                  selected: layout == PanelLayout.grid,
                  onSelected: (_) => setS(() => layout = PanelLayout.grid),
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
      if (catCtl.text.trim().isNotEmpty) {
        store.setPageCat(store.pages.length - 1, catCtl.text);
      }
    }
    name.dispose();
    catCtl.dispose();
  }

  Future<void> _pageMenu(BuildContext context, AppStore store, int i) async {
    final page = store.pages[i];
    final rename = TextEditingController(text: page.name);
    final catCtl = TextEditingController(text: page.cat);
    final height =
        TextEditingController(text: page.canvasHeight.toStringAsFixed(0));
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
                decoration:
                    const InputDecoration(labelText: '页面名称', isDense: true),
                onSubmitted: (v) => store.renamePage(i, v),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: catCtl,
                decoration: const InputDecoration(
                    labelText: '分类 / 房间（留空 = 未分类）',
                    hintText: '客厅 / 卧室 / 灯类 / 传感器',
                    isDense: true),
                onChanged: (v) => store.setPageCat(i, v),
              ),
              if (store.pageCats().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: store
                        .pageCats()
                        .map((c) => ActionChip(
                              label: Text(c,
                                  style: const TextStyle(fontSize: 10)),
                              visualDensity: VisualDensity.compact,
                              onPressed: () {
                                catCtl.text = c;
                                store.setPageCat(i, c);
                                setS(() {});
                              },
                            ))
                        .toList(),
                  ),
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
                  title:
                      const Text('拖动时对齐吸附', style: TextStyle(fontSize: 13)),
                  subtitle: const Text('靠近其它控件边缘/中心才吸附；关掉则完全跟手',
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
                      labelText: '画布高度（留空 = 自动贴合内容）',
                      isDense: true),
                  onSubmitted: (v) {
                    final d = double.tryParse(v);
                    if (d == null) {
                      store.fitCanvas();
                    } else {
                      store.setCanvasHeight(i, d);
                    }
                    setS(() {});
                  },
                ),
                const SizedBox(height: 4),
                Wrap(spacing: 6, children: [
                  // 高度自动贴合最下面那个控件（每次改动也会自动算）
                  TextButton.icon(
                    onPressed: () {
                      store.fitCanvas();
                      height.text =
                          store.pages[i].canvasHeight.toStringAsFixed(0);
                      setS(() {});
                    },
                    icon: const Icon(Icons.vertical_align_bottom, size: 17),
                    label: const Text('贴合内容高度',
                        style: TextStyle(fontSize: 12)),
                  ),
                  // 拖乱了 / 想回到整齐排列时，一键按各控件的宽高档位重排
                  TextButton.icon(
                    onPressed: () {
                      store.autoArrangePage(i);
                      height.text =
                          store.pages[i].canvasHeight.toStringAsFixed(0);
                      setS(() {});
                    },
                    icon: const Icon(Icons.auto_awesome_mosaic_outlined,
                        size: 17),
                    label: const Text('重新自动排布',
                        style: TextStyle(fontSize: 12)),
                  ),
                ]),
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
                    store.setPageCat(i, catCtl.text);
                    if (page.layout == PanelLayout.free) {
                      final d = double.tryParse(height.text);
                      if (d == null) {
                        store.fitCanvas();
                      } else {
                        store.setCanvasHeight(i, d);
                      }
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
    catCtl.dispose();
    height.dispose();
  }

  // ---------------- 网格模式 ----------------
  Widget _gridView(BuildContext context, AppStore store, PanelPage page) {
    return LayoutBuilder(builder: (context, box) {
      const pad = 10.0;
      const gap = 9.0;
      const cols = 4;
      final full = box.maxWidth - pad * 2;
      final unit = (full - gap * (cols - 1)) / cols;
      double widthFor(int cs) =>
          unit * cs.clamp(1, cols) + gap * (cs.clamp(1, cols) - 1);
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
                        final width = widthFor(w.colSpan);
                        final tall = w.type == PanelWidgetType.chart ||
                            w.type == PanelWidgetType.log ||
                            w.type == PanelWidgetType.joystick ||
                            w.type == PanelWidgetType.camera ||
                            w.type == PanelWidgetType.console ||
                            w.type == PanelWidgetType.remote ||
                            w.type == PanelWidgetType.gauge;
                        final height =
                            tall ? w.gridHeight() + 60 : w.gridHeight();
                        Widget tile = Container(
                          key: ValueKey('tile_${w.id}'),
                          width: width,
                          height: height,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: candidate.isNotEmpty
                                ? Border.all(
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                    width: 2)
                                : null,
                          ),
                          child: PanelCard(
                            w: w,
                            index: i,
                            height: height,
                            onEdit: () => _edit(context, w),
                            onDelete: () => _confirmDelete(context, store, w),
                            // 网格页也能调大小：点卡片弹出宽高档位
                            onTap: () => _quickSize(context, store, w),
                          ),
                        );
                        // 编辑模式：按住卡片任意位置即可拖动重排
                        if (store.editing) {
                          tile = LongPressDraggable<int>(
                            data: i,
                            dragAnchorStrategy:
                                pointerDragAnchorStrategy,
                            feedback: Material(
                              color: Colors.transparent,
                              child: SizedBox(
                                width: width,
                                height: height,
                                child: Opacity(opacity: 0.9, child: tile),
                              ),
                            ),
                            childWhenDragging: Opacity(opacity: 0.25, child: tile),
                            child: tile,
                          );
                        }
                        return tile;
                      },
                    ),
                ],
              ),
      );
    });
  }

  // ---------------- 自由画布模式 ----------------
  Widget _freeView(BuildContext context, AppStore store, PanelPage page) {
    final editing = store.editing;
    return LayoutBuilder(builder: (context, box) {
      final scale = (box.maxWidth - 16) / kDesignWidth;
      final canvasW = kDesignWidth * scale;
      final canvasH = page.canvasHeight * scale + 40;
      return Stack(children: [
        SingleChildScrollView(
        controller: _canvasScroll,
        // 编辑模式禁用滚动，避免竖向拖动被滚动条抢走（这是之前拖不准的主因）
        physics: editing ? const NeverScrollableScrollPhysics() : null,
        child: Center(
          child: Listener(
            // 手指数归零时强制重置手势状态，避免手势残留导致"拖一个动好几个"
            onPointerDown: (_) => _pointers++,
            onPointerUp: (_) {
              _pointers = _pointers > 0 ? _pointers - 1 : 0;
              if (_pointers == 0 && _gestureBusy) setState(_resetGesture);
            },
            onPointerCancel: (_) {
              _pointers = _pointers > 0 ? _pointers - 1 : 0;
              if (_pointers == 0 && _gestureBusy) setState(_resetGesture);
            },
            child: SizedBox(
            width: canvasW,
            height: canvasH,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 画布背景：编辑模式下拖空白处可滚动，点空白取消选中
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: editing
                        ? () => setState(() => _selId = null)
                        : null,
                    onPanUpdate: editing
                        ? (d) {
                            if (!_canvasScroll.hasClients) return;
                            final max = _canvasScroll.position.maxScrollExtent;
                            final v = (_canvasScroll.offset - d.delta.dy)
                                .clamp(0.0, max);
                            _canvasScroll.jumpTo(v);
                          }
                        : null,
                    child: CustomPaint(
                      painter: _GridPainter(
                        step: (page.grid * scale).clamp(6.0, 40.0),
                        color: Theme.of(context)
                            .colorScheme
                            .onSurface
                            .withOpacity(editing ? 0.07 : 0.03),
                      ),
                    ),
                  ),
                ),
                // 对齐参考线
                if (_guideX != null)
                  Positioned(
                    left: _guideX! * scale,
                    top: 0,
                    bottom: 0,
                    child: IgnorePointer(
                        child: Container(width: 1.2, color: Colors.amber)),
                  ),
                if (_guideY != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: _guideY! * scale,
                    child: IgnorePointer(
                        child: Container(height: 1.2, color: Colors.amber)),
                  ),
                // 控件 + 选中框 + 缩放手柄
                for (int i = 0; i < page.widgets.length; i++) ...[
                  _freeCard(context, store, page, i, scale),
                  if (editing && _selId == page.widgets[i].id)
                    _resizeHandle(context, store, page.widgets[i], scale),
                ],
              ],
            ),
          ),
          ),
        ),
        ),
        // 编辑模式的浮动滚动按钮：控件占满屏幕时没法拖空白处滚动，用这个滚
        if (editing && canvasH > box.maxHeight + 24) ...[
          Positioned(
            right: 10,
            bottom: 138,
            child: _canvasScrollButton(
              icon: Icons.keyboard_arrow_up,
              tooltip: '向上滚一屏',
              onTap: () => _scrollCanvasBy(-box.maxHeight * 0.7),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 82,
            child: _canvasScrollButton(
              icon: Icons.keyboard_arrow_down,
              tooltip: '向下滚一屏',
              onTap: () => _scrollCanvasBy(box.maxHeight * 0.7),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 26,
            child: _canvasScrollButton(
              icon: Icons.vertical_align_top,
              tooltip: '回到顶部',
              onTap: () => _scrollCanvasBy(-1e6),
            ),
          ),
        ],
      ]);
    });
  }

  /// 编辑模式浮动的"滚动一屏"按钮
  Widget _canvasScrollButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withOpacity(0.42),
        shape: const CircleBorder(),
        elevation: 3,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Icon(icon, size: 22, color: Colors.white),
          ),
        ),
      ),
    );
  }

  void _scrollCanvasBy(double dy) {
    if (!_canvasScroll.hasClients) return;
    final pos = _canvasScroll.position;
    final target = (_canvasScroll.offset + dy).clamp(0.0, pos.maxScrollExtent);
    _canvasScroll.animateTo(target.toDouble(),
        duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
  }

  Widget _freeCard(BuildContext context, AppStore store, PanelPage page, int i,
      double scale) {
    final w = page.widgets[i];
    final editing = store.editing;
    final selected = _selId == w.id;
    final dragging = _dragId == w.id;

    final Widget card = PanelCard(
      w: w,
      index: i,
      // 传设计尺寸（不是缩放后的像素），否则卡片内部的"小尺寸"判断会失效
      height: w.h,
      freeMode: true,
      onEdit: () => _edit(context, w),
      onDelete: () => _confirmDelete(context, store, w),
    );

    Widget body = Stack(
      children: [
        // 拖动中的卡片轻微放大，视觉反馈（保持树结构不变，避免手势错位）
        Transform.scale(scale: dragging ? 1.02 : 1.0, child: card),
        if (selected)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 1.6),
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
      ],
    );

    if (editing) {
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 从按下那一刻算位移，手指移动多少卡片就走多少（否则会被 18px 触摸阈值吞掉）
        dragStartBehavior: DragStartBehavior.down,
        onTap: () => setState(() => _selId = w.id),
        onPanStart: (d) {
          // 同一时间只允许一个控件在被拖动（多指/残留手势都不会牵连其它控件）
          if (_gestureBusy && _dragId != w.id) return;
          _dragId = w.id;
          _resizeId = null;
          _selId = w.id;
          _origin = Rect.fromLTWH(w.x, w.y, w.w, w.h);
          _moved = Offset.zero;
          setState(() {
            _guideX = null;
            _guideY = null;
          });
        },
        onPanUpdate: (d) {
          if (_dragId != w.id) return;
          _onDrag(store, page, d.delta, scale);
        },
        onPanEnd: (_) => _onDragEnd(store, page),
        onPanCancel: () => _onDragEnd(store, page),
        child: body,
      );
    }

    return Positioned(
      // key 必须唯一：否则重建后手势会串到别的控件上（"拖一个动好几个"的根因）
      key: ValueKey('card_${w.id}'),
      left: w.x * scale,
      top: w.y * scale,
      width: w.w * scale,
      height: w.h * scale,
      child: body,
    );
  }

  /// 拖动：用「起点矩形 + 累计位移」计算，避免逐帧累加漂移；只在阈值内做对齐吸附
  void _onDrag(AppStore store, PanelPage page, Offset delta, double scale) {
    final w = _byId(page, _dragId);
    if (w == null) return;
    final origin = _origin ?? Rect.fromLTWH(w.x, w.y, w.w, w.h);
    _moved += delta;
    var nx = origin.left + _moved.dx / scale;
    var ny = origin.top + _moved.dy / scale;

    double? gx;
    double? gy;
    if (page.snap) {
      const thr = 4.0;
      var bestX = thr;
      var bestY = thr;
      double? adjX;
      double? adjY;
      final mx = [nx, nx + w.w / 2, nx + w.w];
      final my = [ny, ny + w.h / 2, ny + w.h];

      for (final o in page.widgets) {
        if (o.id == w.id) continue;
        for (final m in mx) {
          for (final t in [o.x, o.x + o.w / 2, o.x + o.w]) {
            final d = (t - m).abs();
            if (d < bestX) {
              bestX = d;
              adjX = t - m;
              gx = t;
            }
          }
        }
        for (final m in my) {
          for (final t in [o.y, o.y + o.h / 2, o.y + o.h]) {
            final d = (t - m).abs();
            if (d < bestY) {
              bestY = d;
              adjY = t - m;
              gy = t;
            }
          }
        }
      }
      // 画布左右/上下边界也能吸附
      for (final m in mx) {
        for (final t in [0.0, kDesignWidth]) {
          final d = (t - m).abs();
          if (d < bestX) {
            bestX = d;
            adjX = t - m;
            gx = t;
          }
        }
      }
      for (final m in my) {
        for (final t in [0.0, page.canvasHeight]) {
          final d = (t - m).abs();
          if (d < bestY) {
            bestY = d;
            adjY = t - m;
            gy = t;
          }
        }
      }
      if (adjX != null) nx += adjX;
      if (adjY != null) ny += adjY;
    }

    final maxX = kDesignWidth - w.w;
    final maxY = page.canvasHeight - w.h;
    nx = nx.clamp(0.0, maxX < 0 ? 0.0 : maxX).toDouble();
    ny = ny.clamp(0.0, maxY < 0 ? 0.0 : maxY).toDouble();

    store.setWidgetRect(w, nx, ny);
    setState(() {
      _guideX = gx;
      _guideY = gy;
    });
  }

  void _onDragEnd(AppStore store, PanelPage page) {
    final w = _byId(page, _dragId);
    setState(_resetGesture);
    if (w != null) store.setWidgetRect(w, w.x, w.y, persist: true);
  }

  Widget _resizeHandle(
      BuildContext context, AppStore store, PanelWidget w, double scale) {
    final left = (w.x + w.w) * scale - 22;
    final top = (w.y + w.h) * scale - 22;
    return Positioned(
      key: ValueKey('handle_${w.id}'),
      left: left < 0 ? 0 : left,
      top: top < 0 ? 0 : top,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onPanStart: (d) {
          if (_gestureBusy && _resizeId != w.id) return;
          _resizeId = w.id;
          _dragId = null;
          _selId = w.id;
          _origin = Rect.fromLTWH(w.x, w.y, w.w, w.h);
          _moved = Offset.zero;
        },
        onPanUpdate: (d) {
          if (_resizeId != w.id) return;
          final target = _byId(store.page, _resizeId) ?? w;
          final origin = _origin ?? Rect.fromLTWH(w.x, w.y, w.w, w.h);
          _moved += d.delta;
          store.setWidgetSize(target, origin.width + _moved.dx / scale,
              origin.height + _moved.dy / scale);
        },
        onPanEnd: (_) {
          final target = _byId(store.page, _resizeId) ?? w;
          setState(_resetGesture);
          store.setWidgetSize(target, target.w, target.h, persist: true);
        },
        onPanCancel: () => setState(_resetGesture),
        child: Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(9),
              bottomRight: Radius.circular(15),
            ),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 3, spreadRadius: 0)
            ],
          ),
          alignment: Alignment.bottomRight,
          child: const Padding(
            padding: EdgeInsets.all(3),
            child: Icon(Icons.open_in_full, size: 13, color: Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _emptyHint(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 80),
        child: Center(
          child: Column(children: [
            Icon(Icons.dashboard_customize_outlined,
                size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            const Text('这个页面是空的',
                style: TextStyle(fontSize: 13)),
            const SizedBox(height: 6),
            Text('点右上角铅笔进入编辑模式，底部会出现控件库，点一下就添加',
                textAlign: TextAlign.center,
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

  /// 网格页点卡片：直接改宽度档位 / 高度档位（不用进编辑页也能放大缩小）
  Future<void> _quickSize(
      BuildContext context, AppStore store, PanelWidget w) async {
    await showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '大小 · ${w.title.isEmpty ? widgetTypeName(w.type) : w.title}',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                const Text('宽度', style: TextStyle(fontSize: 11)),
                const SizedBox(height: 5),
                Wrap(spacing: 6, children: [
                  for (int cs = 1; cs <= 4; cs++)
                    ChoiceChip(
                      label: Text(['1/4 行', '半行', '3/4 行', '整行'][cs - 1],
                          style: const TextStyle(fontSize: 10)),
                      visualDensity: VisualDensity.compact,
                      selected: w.colSpan == cs,
                      onSelected: (_) {
                        w.colSpan = cs;
                        w.span = cs >= 4 ? 2 : 1;
                        store.applyWidgetChange();
                        setS(() {});
                      },
                    ),
                ]),
                const SizedBox(height: 10),
                const Text('高度', style: TextStyle(fontSize: 11)),
                const SizedBox(height: 5),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (int i = 0; i < PanelWidget.heightLevels.length; i++)
                    ChoiceChip(
                      label: Text(
                          ['迷你', '超小', '小', '标准', '大', '特大'][i],
                          style: const TextStyle(fontSize: 10)),
                      visualDensity: VisualDensity.compact,
                      selected: w.heightLevel == i,
                      onSelected: (_) {
                        w.heightLevel = i;
                        store.applyWidgetChange();
                        setS(() {});
                      },
                    ),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _confirmDelete(ctx, store, w);
                    },
                    icon: const Icon(Icons.delete_outline,
                        size: 17, color: Colors.red),
                    label:
                        const Text('删除', style: TextStyle(color: Colors.red)),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _edit(context, w);
                    },
                    child: const Text('更多参数'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('完成'),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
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

/// 标签栏 / 左右滑动的显示顺序：未分类在前，其后按分类首次出现的顺序分组
List<int> displayedOrder(List<PanelPage> pages) {
  final keys = <String>[];
  for (final p in pages) {
    final c = p.cat.trim();
    if (!keys.contains(c)) keys.add(c);
  }
  final empty = <String>[];
  final others = <String>[];
  for (final k in keys) {
    (k.isEmpty ? empty : others).add(k);
  }
  final out = <int>[];
  for (final k in [...empty, ...others]) {
    for (int i = 0; i < pages.length; i++) {
      if (pages[i].cat.trim() == k) out.add(i);
    }
  }
  return out;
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
