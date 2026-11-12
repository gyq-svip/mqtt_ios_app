// 主面板：可自定义控件布局，编辑模式下拖拽排序 / 编辑 / 删除。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import '../widgets/panel_card.dart';
import 'edit_widget_screen.dart';

class PanelScreen extends StatelessWidget {
  const PanelScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, box) {
          const pad = 12.0;
          const gap = 10.0;
          final full = box.maxWidth - pad * 2;
          final half = (full - gap) / 2;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(pad),
            child: store.widgets.isEmpty
                ? _emptyHint(context)
                : Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (int i = 0; i < store.widgets.length; i++)
                        _slot(context, store, i, store.widgets[i].span == 2 ? full : half),
                    ],
                  ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add, size: 19),
        label: Text(store.editing ? '添加控件' : '添加'),
      ),
    );
  }

  Widget _emptyHint(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 90),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.dashboard_customize_outlined,
                  size: 54, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 14),
              const Text('面板是空的，点右下角添加控件',
                  style: TextStyle(fontSize: 14)),
              const SizedBox(height: 8),
              Text('开关 / 按钮 / 数值 / 曲线 / 日志 / 滑杆 都能自己加',
                  style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55))),
            ],
          ),
        ),
      );

  Widget _slot(BuildContext context, AppStore store, int index, double width) =>
      DragTarget<int>(
        onWillAcceptWithDetails: (d) => d.data != index,
        onAcceptWithDetails: (d) => store.moveWidget(d.data, index),
        builder: (context, candidate, rejected) {
          final hot = candidate.isNotEmpty;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: width,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: hot
                  ? Border.all(
                      color: Theme.of(context).colorScheme.primary, width: 2)
                  : null,
            ),
            child: PanelCard(
              w: store.widgets[index],
              index: index,
              onEdit: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => EditWidgetScreen(store.widgets[index])),
              ),
              onDelete: () => _confirmDelete(context, store, index),
            ),
          );
        },
      );

  Future<void> _confirmDelete(
      BuildContext context, AppStore store, int index) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('删除控件'),
        content: Text('确定删除「${store.widgets[index].title}」？'),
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
    if (ok == true) store.removeWidget(store.widgets[index]);
  }

  void _add(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('选择控件类型',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('每个控件都能绑定任意 MQTT 主题和参数',
                  style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.6))),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in PanelWidgetType.values)
                    SizedBox(
                      width: 104,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 10),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: Icon(_iconForType(t), size: 17),
                        label: Text(widgetTypeName(t),
                            style: const TextStyle(fontSize: 11)),
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => EditWidgetScreen(
                                null,
                                initialType: t,
                                initialSpan: (t == PanelWidgetType.chart ||
                                        t == PanelWidgetType.log ||
                                        t == PanelWidgetType.group)
                                    ? 2
                                    : 1,
                              ),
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
    }
  }
}
