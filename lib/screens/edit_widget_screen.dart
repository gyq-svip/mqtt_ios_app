// 通用控件编辑器：按控件类型只显示相关参数，所有参数都可自定义。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import '../widgets/panel_card.dart';

const List<Color> kPalette = [
  Color(0xFF26C6DA),
  Color(0xFF42A5F5),
  Color(0xFF66BB6A),
  Color(0xFFFFA726),
  Color(0xFFEF5350),
  Color(0xFFAB47BC),
  Color(0xFFEC407A),
  Color(0xFF607D8B),
];

class EditWidgetScreen extends StatefulWidget {
  final PanelWidget? existing;
  final PanelWidgetType? initialType;
  final int? initialSpan;
  const EditWidgetScreen(this.existing,
      {super.key, this.initialType, this.initialSpan});

  @override
  State<EditWidgetScreen> createState() => _EditWidgetScreenState();
}

class _EditWidgetScreenState extends State<EditWidgetScreen> {
  late PanelWidget w;
  final _c = <String, TextEditingController>{};

  final List<String> _fields = [
    'title', 'text', 'topic', 'pubTopic', 'payload', 'payloadOn',
    'payloadOff', 'jsonPath', 'valueOn', 'unit', 'filter',
    'min', 'max', 'decimals', 'maxPoints',
  ];

  TextEditingController ctl(String k) => _c[k]!;

  @override
  void initState() {
    super.initState();
    w = widget.existing == null
        ? PanelWidget(
            id: 'w${DateTime.now().microsecondsSinceEpoch}',
            type: widget.initialType ?? PanelWidgetType.button,
            span: widget.initialSpan ?? 1,
          )
        : PanelWidget.fromJson(widget.existing!.toJson());
    final vals = <String, String>{
      'title': w.title,
      'text': w.text,
      'topic': w.topic,
      'pubTopic': w.pubTopic,
      'payload': w.payload,
      'payloadOn': w.payloadOn,
      'payloadOff': w.payloadOff,
      'jsonPath': w.jsonPath,
      'valueOn': w.valueOn,
      'unit': w.unit,
      'filter': w.filter,
      'min': w.min.toStringAsFixed(0),
      'max': w.max.toStringAsFixed(0),
      'decimals': w.decimals.toString(),
      'maxPoints': w.maxPoints.toString(),
    };
    for (final f in _fields) {
      _c[f] = TextEditingController(text: vals[f] ?? '');
    }
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    w.title = ctl('title').text.trim();
    w.text = ctl('text').text.trim();
    w.topic = ctl('topic').text.trim();
    w.pubTopic = ctl('pubTopic').text.trim();
    w.payload = ctl('payload').text;
    w.payloadOn = ctl('payloadOn').text;
    w.payloadOff = ctl('payloadOff').text;
    w.jsonPath = ctl('jsonPath').text.trim();
    w.valueOn = ctl('valueOn').text.trim();
    w.unit = ctl('unit').text.trim();
    w.filter = ctl('filter').text.trim();
    w.min = double.tryParse(ctl('min').text) ?? 0;
    w.max = double.tryParse(ctl('max').text) ?? 100;
    w.decimals = int.tryParse(ctl('decimals').text) ?? 1;
    w.maxPoints = int.tryParse(ctl('maxPoints').text) ?? 120;
    final store = Provider.of<AppStore>(context, listen: false);
    if (widget.existing == null) {
      store.addWidget(w);
    } else {
      store.updateWidget(widget.existing!, w);
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _tf(String key, String label, {String? hint, TextInputType? type}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctl(key),
          keyboardType: type,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            isDense: true,
            border: const OutlineInputBorder(),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          style: const TextStyle(fontSize: 13),
        ),
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
        child: Text(t,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    final t = w.type;
    final isGroup = t == PanelWidgetType.group;
    final subscribes = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.value ||
        t == PanelWidgetType.chart ||
        t == PanelWidgetType.indicator ||
        t == PanelWidgetType.log;
    final publishes = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.button ||
        t == PanelWidgetType.slider;
    final usesJson = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.value ||
        t == PanelWidgetType.chart ||
        t == PanelWidgetType.indicator;
    final isChart = t == PanelWidgetType.chart;
    final isSlider = t == PanelWidgetType.slider;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '添加控件' : '编辑控件'),
        actions: [
          TextButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // ---- 类型 ----
          DropdownButtonFormField<PanelWidgetType>(
            value: w.type,
            decoration: const InputDecoration(
                labelText: '控件类型', border: OutlineInputBorder(), isDense: true),
            items: PanelWidgetType.values
                .map((e) => DropdownMenuItem(
                    value: e, child: Text(widgetTypeName(e))))
                .toList(),
            onChanged: (v) => setState(() => w.type = v ?? w.type),
          ),
          const SizedBox(height: 10),
          _tf('title', '标题', hint: '例如：客厅灯 / 温度'),

          // ---- 布局 ----
          _section('布局与外观'),
          Row(
            children: [
              const Text('宽度', style: TextStyle(fontSize: 13)),
              const SizedBox(width: 10),
              ChoiceChip(
                label: const Text('半行'),
                selected: w.span == 1,
                onSelected: (_) => setState(() => w.span = 1),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('整行'),
                selected: w.span == 2,
                onSelected: (_) => setState(() => w.span = 2),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('主题色', style: TextStyle(fontSize: 13)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 9,
            children: [
              for (final c in kPalette)
                GestureDetector(
                  onTap: () => setState(() => w.color = c.value),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: w.color == c.value
                          ? Border.all(color: Colors.white, width: 2.5)
                          : null,
                    ),
                    child: w.color == c.value
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                ),
              GestureDetector(
                onTap: () => setState(() => w.color = 0),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: w.color == 0
                            ? Theme.of(context).colorScheme.primary
                            : Colors.grey),
                  ),
                  child: w.color == 0
                      ? Icon(Icons.check,
                          size: 16, color: Theme.of(context).colorScheme.primary)
                      : null,
                ),
              ),
            ],
          ),

          // ---- 图标 ----
          _section('图标'),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              GestureDetector(
                onTap: () => setState(() => w.icon = 0),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                        color: w.icon == 0
                            ? Theme.of(context).colorScheme.primary
                            : Colors.grey.withOpacity(0.4)),
                  ),
                  child: Center(
                      child: Text('默认',
                          style: TextStyle(
                              fontSize: 9,
                              color: w.icon == 0
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.grey))),
                ),
              ),
              for (int gi = 1; gi <= kIconCount; gi++)
                GestureDetector(
                  onTap: () => setState(() => w.icon = gi),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: w.icon == gi
                          ? Theme.of(context).colorScheme.primary.withOpacity(0.2)
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(9),
                      border: w.icon == gi
                          ? Border.all(
                              color: Theme.of(context).colorScheme.primary)
                          : null,
                    ),
                    child: Icon(iconByIndex(gi),
                        size: 19,
                        color: w.icon == gi
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurface),
                  ),
                ),
            ],
          ),

          // ---- 分组标题 ----
          if (isGroup) ...[
            _section('分组'),
            _tf('text', '副标题 / 说明', hint: '例如：节点 relay1 · 主题 cmd/relay1'),
          ],

          // ---- 订阅 ----
          if (subscribes && !isGroup) ...[
            _section('订阅（接收数据）'),
            _tf('topic', '订阅主题', hint: 'sensors/dht22/temperature'),
            if (usesJson)
              _tf('jsonPath', 'JSON 取值路径',
                  hint: '留空=原始值；JSON 时填 a 或 data.temp'),
            if (t == PanelWidgetType.log)
              _tf('filter', '日志过滤', hint: '主题或内容关键字，留空显示全部'),
          ],

          // ---- 发布 ----
          if (publishes) ...[
            _section('发布（发送命令）'),
            _tf('pubTopic', '发布主题', hint: 'cmd/relay1'),
            if (t == PanelWidgetType.switcher) ...[
              _tf('payloadOn', '开启时发送', hint: 'JDQaon'),
              _tf('payloadOff', '关闭时发送', hint: 'JDQaoff'),
              _tf('valueOn', '判定"开"的值', hint: '1 / true / on'),
            ],
            if (t == PanelWidgetType.button)
              _tf('payload', '发送内容', hint: 'JDQallon'),
            if (isSlider) ...[
              _tf('payload', '内容模板（{v} 替换为数值）', hint: 'SET:{v} 或直接 {v}'),
              _tf('min', '最小值', type: TextInputType.number),
              _tf('max', '最大值', type: TextInputType.number),
              _tf('decimals', '小数位', type: TextInputType.number),
            ],
            SwitchListTile(
              title: const Text('retain 保留消息', style: TextStyle(fontSize: 13)),
              value: w.retain,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => w.retain = v),
            ),
            Row(
              children: [
                const Text('QoS', style: TextStyle(fontSize: 13)),
                const SizedBox(width: 12),
                for (final q in [0, 1, 2]) ...[
                  ChoiceChip(
                    label: Text('$q'),
                    selected: w.qos == q,
                    onSelected: (_) => setState(() => w.qos = q),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ],

          // ---- 显示 ----
          if (t == PanelWidgetType.value || isChart) ...[
            _section('显示'),
            _tf('unit', '单位', hint: '°C / % / V'),
            _tf('decimals', '小数位', type: TextInputType.number),
          ],
          if (isChart) ...[
            SwitchListTile(
              title: const Text('Y 轴自动缩放', style: TextStyle(fontSize: 13)),
              value: w.autoRange,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => w.autoRange = v),
            ),
            if (!w.autoRange) ...[
              _tf('min', 'Y 轴下限', type: TextInputType.number),
              _tf('max', 'Y 轴上限', type: TextInputType.number),
            ],
            _tf('maxPoints', '保留数据点数', type: TextInputType.number),
          ],

          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save, size: 18),
            label: const Text('保存控件'),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }
}
