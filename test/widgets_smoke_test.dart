// 冒烟测试：把每种控件在「正常尺寸 / 迷你尺寸」下各渲染一遍，
// 主要是抓布局溢出、约束非法的异常（新控件最容易在这里翻车）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:mqtt_controller/app_store.dart';
import 'package:mqtt_controller/models.dart';
import 'package:mqtt_controller/widget_library.dart';
import 'package:mqtt_controller/widgets/panel_card.dart';

Widget _host(AppStore store, PanelWidget w, double width, double height) {
  return ChangeNotifierProvider<AppStore>.value(
    value: store,
    child: MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            height: height,
            child: PanelCard(
              w: w,
              index: 0,
              height: height,
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  for (final t in PanelWidgetType.values) {
    for (final size in const [
      [336.0, 180.0],
      [104.0, 52.0],
      [72.0, 36.0],
    ]) {
      testWidgets('渲染 ${widgetTypeName(t)} @ ${size[0]}x${size[1]}',
          (tester) async {
        final store = AppStore();
        final w = sampleWidget(t, 'w_smoke');
        if (t == PanelWidgetType.camera) {
          // 测试环境不发真实网络请求
          w.url = '';
        }
        if (t == PanelWidgetType.chart) {
          w.series = [
            ChartSeries(label: 'a', topic: 'demo/a', color: 0xFFFFA726),
            ChartSeries(label: 'b', topic: 'demo/b', color: 0xFF42A5F5),
            ChartSeries(label: 'c', topic: 'demo/c', color: 0xFF66BB6A),
            ChartSeries(label: 'd', topic: 'demo/d', color: 0xFFAB47BC),
          ];
        }
        await tester.pumpWidget(_host(store, w, size[0], size[1]));
        await tester.pump(const Duration(milliseconds: 60));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
