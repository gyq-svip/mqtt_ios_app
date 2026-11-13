// 纯逻辑测试：定时任务判定、页面分类排序、模板渲染
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_controller/models.dart';
import 'package:mqtt_controller/screens/panel_screen.dart';

void main() {
  group('定时任务', () {
    test('时间到且星期匹配才触发', () {
      final t = ScheduledTask(id: 'a', hour: 7, minute: 30, weekdays: [1, 3]);
      // 2026-11-16 是周一
      final mon = DateTime(2026, 11, 16, 7, 30);
      final tue = DateTime(2026, 11, 17, 7, 30);
      final monLate = DateTime(2026, 11, 16, 7, 31);
      expect(t.dueAt(mon), isTrue);
      expect(t.dueAt(tue), isFalse);
      expect(t.dueAt(monLate), isFalse);
    });

    test('同一分钟只跑一次', () {
      final t = ScheduledTask(id: 'a', hour: 7, minute: 30);
      final now = DateTime(2026, 11, 16, 7, 30);
      expect(t.dueAt(now), isTrue);
      t.markRun(now);
      expect(t.dueAt(now), isFalse);
      // 第二天同一时刻又能跑
      expect(t.dueAt(now.add(const Duration(days: 1))), isTrue);
    });

    test('停用就不跑', () {
      final t = ScheduledTask(id: 'a', hour: 7, minute: 30, enabled: false);
      expect(t.dueAt(DateTime(2026, 11, 16, 7, 30)), isFalse);
    });

    test('重复描述', () {
      expect(ScheduledTask(id: 'a').repeatText, '每天');
      expect(ScheduledTask(id: 'a', weekdays: [1, 2, 3, 4, 5]).repeatText,
          '工作日');
      expect(ScheduledTask(id: 'a', weekdays: [6, 7]).repeatText, '六、日');
    });
  });

  group('页面分类排序', () {
    test('未分类排最前，同分类聚在一起', () {
      final pages = [
        PanelPage(id: '0', name: 'a', cat: '客厅'),
        PanelPage(id: '1', name: 'b', cat: ''),
        PanelPage(id: '2', name: 'c', cat: '卧室'),
        PanelPage(id: '3', name: 'd', cat: '客厅'),
      ];
      expect(displayedOrder(pages), [1, 0, 3, 2]);
    });
  });

  group('文本模板', () {
    test('多主题拼接 + 小数位', () {
      final latest = {'a/t': '23.456', 'a/h': '{"v":61}'};
      expect(
        renderTemplate('温度 {a/t} · {a/h:v}%', latest),
        '温度 23.456 · 61%',
      );
    });

    test('抽出被引用的主题', () {
      expect(templateTopics('T {a/t} H {a/h:v} {v} {v.2}'),
          {'a/t', 'a/h'});
    });
  });

  group('红外', () {
    test('编码往返序列化', () {
      final b = RemoteButton(label: '电源', code: 'NEC:0x20DF10EF', color: 1);
      final c = RemoteButton.fromJson(b.toJson());
      expect(c.label, '电源');
      expect(c.code, 'NEC:0x20DF10EF');
      expect(c.color, 1);
    });

    test('默认按键不少于 8 个', () {
      expect(defaultRemoteButtons().length >= 8, isTrue);
    });
  });
}
