// 通用控件编辑器：按类型只显示相关参数，所有参数都可自定义。
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app_store.dart';
import '../models.dart';
import '../widget_library.dart';
import '../widgets/panel_card.dart';
import 'ir_learn_screen.dart';
import 'remote_edit_screen.dart';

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
  final PanelWidget? initial;
  final bool freeMode;

  const EditWidgetScreen(this.existing,
      {super.key,
      this.initialType,
      this.initialSpan,
      this.initial,
      this.freeMode = false});

  @override
  State<EditWidgetScreen> createState() => _EditWidgetScreenState();
}

class _EditWidgetScreenState extends State<EditWidgetScreen> {
  late PanelWidget w;
  final _c = <String, TextEditingController>{};
  final List<String> _fields = [
    'title', 'text', 'topic', 'pubTopic', 'payload', 'payloadOn',
    'payloadOff', 'jsonPath', 'valueOn', 'unit', 'filter',
    'min', 'max', 'decimals', 'maxPoints', 'fontSize', 'titleSize',
    'w', 'h', 'joyIntervalMs', 'joyTopicX', 'joyTopicY',
    'textOn', 'textOff', 'url', 'warnAt', 'irCode', 'irHoldMs',
    'dp0', 'dp1', 'dp2', 'dp3', 'dp4',
  ];
  late bool _free;

  TextEditingController ctl(String k) => _c[k]!;

  @override
  void initState() {
    super.initState();
    w = widget.existing != null
        ? PanelWidget.fromJson(widget.existing!.toJson())
        : (widget.initial != null
            ? PanelWidget.fromJson(widget.initial!.toJson())
            : PanelWidget(
                id: 'w${DateTime.now().microsecondsSinceEpoch}',
                type: widget.initialType ?? PanelWidgetType.button,
                span: widget.initialSpan ?? 1));
    _free = widget.freeMode;
    final vals = _buildVals();
    for (final f in _fields) {
      _c[f] = TextEditingController(text: vals[f] ?? '');
    }
  }

  /// 把当前控件参数摊成输入框文本（初始化 / 一键示例后刷新都用它）
  Map<String, String> _buildVals() {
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
      'fontSize': w.fontSize.toStringAsFixed(0),
      'w': w.w.toStringAsFixed(0),
      'h': w.h.toStringAsFixed(0),
      'joyIntervalMs': w.joyIntervalMs.toString(),
      'joyTopicX': w.joyTopicX,
      'joyTopicY': w.joyTopicY,
      'titleSize': w.titleSize > 0 ? w.titleSize.toStringAsFixed(0) : '',
      'textOn': w.textOn,
      'textOff': w.textOff,
      'url': w.url,
      'warnAt': w.warnAt > 0 ? w.warnAt.toStringAsFixed(0) : '',
      'irCode': w.irCode,
      'irHoldMs': w.irHoldMs > 0 ? w.irHoldMs.toString() : '',
    };
    // 方向键：5 个键的内容拆开编辑
    final rawParts = w.payload.split('|');
    final keys = w.dpadKeys();
    for (int i = 0; i < 5; i++) {
      vals['dp$i'] = w.payload.isEmpty
          ? keys[i]
          : (i < rawParts.length ? rawParts[i] : '');
    }
    return vals;
  }

  /// 一键填回该类型的示例参数（保留位置、尺寸、主题色）
  void _applySample() {
    final s = sampleWidget(w.type, w.id);
    s.x = w.x;
    s.y = w.y;
    s.w = w.w;
    s.h = w.h;
    s.titleSize = w.titleSize;
    if (w.color != 0) s.color = w.color;
    setState(() => w = s);
    final vals = _buildVals();
    for (final k in _fields) {
      _c[k]!.text = vals[k] ?? '';
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(milliseconds: 1200),
      content: Text('已填入「${widgetTypeName(w.type)}」的示例参数，可直接改'),
    ));
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _collect() {
    w.title = ctl('title').text.trim();
    w.text = ctl('text').text;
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
    w.fontSize = double.tryParse(ctl('fontSize').text) ?? 14;
    w.w = double.tryParse(ctl('w').text) ?? 160;
    w.h = double.tryParse(ctl('h').text) ?? 100;
    w.joyIntervalMs = int.tryParse(ctl('joyIntervalMs').text) ?? 120;
    w.joyTopicX = ctl('joyTopicX').text.trim();
    w.joyTopicY = ctl('joyTopicY').text.trim();
    w.titleSize = double.tryParse(ctl('titleSize').text) ?? 0;
    w.textOn = ctl('textOn').text;
    w.textOff = ctl('textOff').text;
    w.url = ctl('url').text.trim();
    w.warnAt = double.tryParse(ctl('warnAt').text) ?? 0;
    w.irCode = ctl('irCode').text.trim();
    w.irHoldMs = int.tryParse(ctl('irHoldMs').text.trim()) ?? 0;
    if (w.type == PanelWidgetType.dpad) {
      w.payload = [
        for (int i = 0; i < 5; i++) ctl('dp$i').text.trim(),
      ].join('|');
    }
  }

  void _save() {
    _collect();
    final store = Provider.of<AppStore>(context, listen: false);
    if (widget.existing == null) {
      store.addWidget(w);
    } else {
      store.updateWidget(widget.existing!, w);
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _tf(String key, String label,
          {String? hint, TextInputType? type, int maxLines = 1}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TextField(
          controller: ctl(key),
          keyboardType: type,
          maxLines: maxLines,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            isDense: true,
            border: const OutlineInputBorder(),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          style: const TextStyle(fontSize: 12),
        ),
      );

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 7),
        child: Text(t,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = w.type;
    final isGroup = t == PanelWidgetType.group;
    final subscribes = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.value ||
        t == PanelWidgetType.chart ||
        t == PanelWidgetType.indicator ||
        t == PanelWidgetType.log ||
        t == PanelWidgetType.text ||
        t == PanelWidgetType.gauge ||
        t == PanelWidgetType.console;
    final publishes = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.button ||
        t == PanelWidgetType.slider ||
        t == PanelWidgetType.joystick ||
        t == PanelWidgetType.dpad ||
        t == PanelWidgetType.remote ||
        t == PanelWidgetType.irBtn;
    final usesJson = t == PanelWidgetType.switcher ||
        t == PanelWidgetType.value ||
        t == PanelWidgetType.chart ||
        t == PanelWidgetType.indicator ||
        t == PanelWidgetType.text ||
        t == PanelWidgetType.gauge;
    final isChart = t == PanelWidgetType.chart;
    final isSlider = t == PanelWidgetType.slider;
    final isJoy = t == PanelWidgetType.joystick;
    final isDpad = t == PanelWidgetType.dpad;
    final isText = t == PanelWidgetType.text;
    final isGauge = t == PanelWidgetType.gauge;
    final isCamera = t == PanelWidgetType.camera;
    final isConsole = t == PanelWidgetType.console;
    final isSwitch = t == PanelWidgetType.switcher;
    final isIrBtn = t == PanelWidgetType.irBtn;
    final isButton = t == PanelWidgetType.button;
    final isRemote = t == PanelWidgetType.remote;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '添加控件' : '编辑控件'),
        actions: [
          TextButton(
            onPressed: _applySample,
            child: const Text('填示例', style: TextStyle(fontSize: 12)),
          ),
          TextButton(onPressed: _save, child: const Text('保存')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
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
          const SizedBox(height: 9),
          _tf('title', '标题', hint: '例如：客厅灯 / 温度'),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: cs.primary.withOpacity(0.07),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: cs.primary.withOpacity(0.18)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.tips_and_updates_outlined,
                    size: 14, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(widgetHint(w.type),
                      style: TextStyle(
                          fontSize: 10.5,
                          height: 1.45,
                          color: cs.onSurface.withOpacity(0.78))),
                ),
              ],
            ),
          ),

          // ---------------- 摄像头 ----------------
          if (isCamera) ...[
            _section('摄像头'),
            _tf('url', 'MJPEG 流地址',
                hint: 'http://192.168.71.50/stream 或 http://IP:81/stream'),
            Text(
              'ESP32-CAM 常见地址：http://IP/stream（最新例程）或 http://IP:81/stream（老版）。\n'
              'RTSP 不支持；浏览器里能直接看到画面的地址就能填。',
              style: TextStyle(
                  fontSize: 10,
                  height: 1.5,
                  color: cs.onSurface.withOpacity(0.55)),
            ),
          ],

          // ---------------- 大小 ----------------
          _section('大小'),
          if (!isGroup) ...[
            const Text('高度档位（网格模式）', style: TextStyle(fontSize: 11)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (int i = 0; i < PanelWidget.heightLevels.length; i++)
                  ChoiceChip(
                    label: Text(
                        '${['迷你', '超小', '小', '标准', '大', '特大'][i]} ${PanelWidget.heightLevels[i].toStringAsFixed(0)}',
                        style: const TextStyle(fontSize: 10)),
                    visualDensity: VisualDensity.compact,
                    selected: w.heightLevel == i,
                    onSelected: (_) => setState(() => w.heightLevel = i),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          const Text('宽度（4 列网格，可做出小按钮）',
              style: TextStyle(fontSize: 11)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (int cs = 1; cs <= 4; cs++)
                ChoiceChip(
                  label: Text(['1/4 行', '半行', '3/4 行', '整行'][cs - 1],
                      style: const TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: w.colSpan == cs,
                  onSelected: (_) => setState(() {
                    w.colSpan = cs;
                    w.span = cs >= 4 ? 2 : 1;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => setState(() {
                w.colSpan = 1;
                w.span = 1;
                w.heightLevel = 0;
                w.w = 72;
                w.h = 36;
                ctl('w').text = '72';
                ctl('h').text = '36';
              }),
              icon: const Icon(Icons.smart_button_outlined, size: 16),
              label: const Text('一键设为迷你按钮（红外遥控用）'),
            ),
          ),
          if (_free) ...[
            const SizedBox(height: 10),
            const Text('自由画布尺寸（设计像素，画布宽 360）',
                style: TextStyle(fontSize: 11)),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(
                  child: _tf('w', '宽', type: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(
                  child: _tf('h', '高', type: TextInputType.number)),
            ]),
            Wrap(
              spacing: 6,
              children: [
                for (final preset in [
                  ('迷你键', 48.0, 32.0),
                  ('超小按钮', 56.0, 36.0),
                  ('小按钮', 76.0, 44.0),
                  ('方块', 88.0, 88.0),
                  ('横条', 200.0, 48.0),
                  ('半屏', 168.0, 140.0),
                  ('整行', 336.0, 120.0),
                ])
                  ActionChip(
                    label: Text(preset.$1,
                        style: const TextStyle(fontSize: 10)),
                    onPressed: () {
                      setState(() {
                        w.w = preset.$2;
                        w.h = preset.$3;
                        ctl('w').text = preset.$2.toStringAsFixed(0);
                        ctl('h').text = preset.$3.toStringAsFixed(0);
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text('提示：也可以在画布编辑模式里直接拖右下角调整',
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(0.55))),
          ],

          // ---------------- 外观 ----------------
          _section('外观'),
          const Text('主题色', style: TextStyle(fontSize: 11)),
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            children: [
              for (final c in kPalette)
                GestureDetector(
                  onTap: () => setState(() => w.color = c.value),
                  child: Container(
                    width: 29,
                    height: 29,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: w.color == c.value
                          ? Border.all(color: Colors.white, width: 2.5)
                          : null,
                    ),
                    child: w.color == c.value
                        ? const Icon(Icons.check, size: 15, color: Colors.white)
                        : null,
                  ),
                ),
              GestureDetector(
                onTap: () => setState(() => w.color = 0),
                child: Container(
                  width: 29,
                  height: 29,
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
                          size: 15,
                          color: Theme.of(context).colorScheme.primary)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text('图标', style: TextStyle(fontSize: 11)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              GestureDetector(
                onTap: () => setState(() => w.icon = 0),
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(8),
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
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: w.icon == gi
                          ? Theme.of(context).colorScheme.primary.withOpacity(0.2)
                          : Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: w.icon == gi
                          ? Border.all(
                              color: Theme.of(context).colorScheme.primary)
                          : null,
                    ),
                    child: Icon(iconByIndex(gi),
                        size: 18,
                        color: w.icon == gi
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.onSurface),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 10),
          const Text('标题字号（留空 / 自动 = 按卡片大小给默认值）',
              style: TextStyle(fontSize: 11)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final v in [0, 11, 12, 14, 16, 18, 22, 28])
                ChoiceChip(
                  label: Text(v == 0 ? '自动' : '$v',
                      style: const TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: (v == 0 && w.titleSize <= 0) ||
                      (v > 0 && w.titleSize == v.toDouble()),
                  onSelected: (_) => setState(() {
                    // 点"自动"就清空输入框，方便看出当前是默认值
                    w.titleSize = v.toDouble();
                    ctl('titleSize').text = v == 0 ? '' : '$v';
                  }),
                ),
            ],
          ),
          Row(children: [
            Expanded(
              child: _tf('titleSize', '自定义标题字号（px，空=自动）',
                  type: TextInputType.number),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () {
                ctl('titleSize').text = '';
                setState(() => w.titleSize = 0);
              },
              child: const Text('恢复自动', style: TextStyle(fontSize: 11)),
            ),
          ]),

          if (isGroup) ...[
            _section('分组'),
            _tf('text', '副标题 / 说明'),
          ],

          // ---------------- 订阅 ----------------
          if (subscribes && !isGroup) ...[
            _section('订阅（接收数据）'),
            _tf('topic', isText ? '主订阅主题（对应 {v}，可空）' : '订阅主题',
                hint: 'sensors/dht22/temperature'),
            if (usesJson && !isChart)
              _tf('jsonPath', 'JSON 取值路径',
                  hint: '留空=原始值；JSON 时填 a 或 data.temp'),
            if (t == PanelWidgetType.log || isConsole)
              _tf('filter', '日志过滤', hint: '主题或内容关键字，留空全部'),
          ],

          // ---------------- 曲线多序列 ----------------
          if (isChart) ...[
            _section('曲线序列（可加多条线，不同颜色）'),
            SwitchListTile(
              title: const Text('显示 Y 轴刻度数值',
                  style: TextStyle(fontSize: 12)),
              subtitle: const Text('每条线一根刻度，全部排在左侧、颜色与曲线一致（最多 4 条）',
                  style: TextStyle(fontSize: 10)),
              value: w.axisLabels,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => w.axisLabels = v),
            ),
            SwitchListTile(
              title: const Text('多条线共用 Y 轴',
                  style: TextStyle(fontSize: 12)),
              subtitle: const Text('关闭时每条线按自己范围缩放、各自一根刻度',
                  style: TextStyle(fontSize: 10)),
              value: w.sharedAxis,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => w.sharedAxis = v),
            ),
            for (int i = 0; i < w.series.length; i++)
              _seriesCard(i),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  w.series.add(ChartSeries(
                    label: '曲线${w.series.length + 1}',
                    color: kPalette[w.series.length % kPalette.length].value,
                  ));
                }),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('添加一条线'),
              ),
            ),
            if (w.series.isEmpty)
              _tf('topic', '单曲线订阅主题（不添加序列时用）',
                  hint: 'sensors/dht22/temperature'),
            _tf('maxPoints', '每条线保留点数', type: TextInputType.number),
            _tf('decimals', '图例小数位', type: TextInputType.number),
          ],

          // ---------------- 文本 / 状态 ----------------
          if (isText) ...[
            _section('文本 / 状态显示'),
            _tf('text', '显示模板（可以拼多个主题的值）',
                hint: '温度 {demo/sensor/temp}°C · 湿度 {demo/sensor/humi}%',
                maxLines: 3),
            Text(
              '占位写法：\n'
              '{v} 本控件订阅的值　{v.2} 保留两位小数\n'
              '{主题} 任意主题的原始内容　{主题:JSON路径} 按路径取值\n'
              '例：客厅 {home/temp}°C ／ {home/data:hum}% ／ 状态 {v}',
              style: TextStyle(
                  fontSize: 10,
                  height: 1.55,
                  color: cs.onSurface.withOpacity(0.55)),
            ),
            const SizedBox(height: 8),
            _tf('fontSize', '字号', type: TextInputType.number),
            Row(children: [
              const Text('对齐', style: TextStyle(fontSize: 11)),
              const SizedBox(width: 10),
              for (int a = 0; a < 3; a++) ...[
                ChoiceChip(
                  label: Text(['左', '中', '右'][a],
                      style: const TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: w.align == a,
                  onSelected: (_) => setState(() => w.align = a),
                ),
                const SizedBox(width: 5),
              ],
            ]),
            const SizedBox(height: 10),
            const Text('状态规则：按收到的值显示不同文案和颜色',
                style: TextStyle(fontSize: 11)),
            const SizedBox(height: 6),
            for (int i = 0; i < w.rules.length; i++) _ruleCard(i),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  w.rules.add(ValueRule(match: '', text: '', color: 0));
                }),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('添加状态规则'),
              ),
            ),
            Text('match 填 * 表示"其它值"的默认规则；text 支持 {v}',
                style: TextStyle(
                    fontSize: 10,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withOpacity(0.55))),
          ],

          // ---------------- 发布 ----------------
          if (publishes) ...[
            _section('发布（发送命令）'),
            _tf('pubTopic', '发布主题', hint: 'cmd/relay1'),
            if (isSwitch) ...[
              _tf('payloadOn', '开启时发送', hint: 'JDQaon'),
              _tf('payloadOff', '关闭时发送', hint: 'JDQaoff'),
              _tf('valueOn', '判定"开"的值', hint: '1 / true / on'),
              _tf('textOn', '开启时状态文字（默认 已开启）'),
              _tf('textOff', '关闭时状态文字（默认 已关闭）'),
              _colorRow('开启颜色（默认红）', w.colorOn,
                  (v) => setState(() => w.colorOn = v)),
              _colorRow('关闭颜色（默认灰）', w.colorOff,
                  (v) => setState(() => w.colorOff = v)),
            ],
            if (isButton) ...[
              _tf('payload', '发送内容', hint: 'JDQallon / TOGGLE / BEEP'),
              Row(children: [
                const Text('按键模式', style: TextStyle(fontSize: 11)),
                const SizedBox(width: 10),
                ChoiceChip(
                  label: const Text('点按发送', style: TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: w.buttonMode == 0,
                  onSelected: (_) => setState(() => w.buttonMode = 0),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('按住发送', style: TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: w.buttonMode == 1,
                  onSelected: (_) => setState(() => w.buttonMode = 1),
                ),
              ]),
              const SizedBox(height: 6),
              if (w.buttonMode == 1)
                _tf('payloadOff', '松开发送（可空，如 STOP）', hint: 'STOP'),
              _tf('textOff', '常态文字（空 = 用标题）', hint: '关灯'),
              _tf('textOn', '按下时文字（空 = 同上）', hint: '松手关灯…'),
              // 状态来源：填了主题就把收到的值显示在按钮里，一眼看出当前状态
              _tf('topic', '状态主题（可选，显示当前状态）',
                  hint: 'demo/light/state'),
              _colorRow('常态颜色（默认主题色）', w.colorOff,
                  (v) => setState(() => w.colorOff = v)),
              _colorRow('按下颜色（默认主题色）', w.colorOn,
                  (v) => setState(() => w.colorOn = v)),
              Text('例：常态绿 + 按下红 → 常态颜色选绿、按下颜色选红，一眼看出是否在按。',
                  style: TextStyle(
                      fontSize: 10,
                      color: cs.onSurface.withOpacity(0.55))),
            ],
            if (isSlider) ...[
              _tf('payload', '内容模板（{v} 替换为数值）', hint: 'SET:{v}'),
              _tf('min', '最小值', type: TextInputType.number),
              _tf('max', '最大值', type: TextInputType.number),
              _tf('decimals', '小数位', type: TextInputType.number),
            ],
            if (isDpad) ...[
              const SizedBox(height: 4),
              _tf('dp0', '↑ 上键发送', hint: 'UP / FWD'),
              _tf('dp1', '↓ 下键发送', hint: 'DOWN / BACK'),
              _tf('dp2', '← 左键发送', hint: 'LEFT'),
              _tf('dp3', '→ 右键发送', hint: 'RIGHT'),
              _tf('dp4', '● 中键发送', hint: 'OK / STOP'),
              _tf('payloadOff', '松开（或换方向）时发送，可选', hint: 'STOP'),
              Text('遥控车玩法：上下左右填前进/后退/转向指令，松手发 STOP，手一松车就停。',
                  style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withOpacity(0.55))),
            ],
            if (isJoy) ...[
              _tf('payload', '内容模板（{x} {y} 替换）',
                  hint: '{"x":{x},"y":{y}}'),              _tf('joyTopicX', 'X 轴单独主题（可选）'),
              _tf('joyTopicY', 'Y 轴单独主题（可选）'),
              SwitchListTile(
                title: const Text('拖动时持续发送',
                    style: TextStyle(fontSize: 12)),
                subtitle: const Text('关闭则只在松手时发一次',
                    style: TextStyle(fontSize: 10)),
                value: w.joySendContinuous,
                dense: true,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) =>
                    setState(() => w.joySendContinuous = v),
              ),
              if (w.joySendContinuous)
                _tf('joyIntervalMs', '发送间隔(毫秒)',
                    type: TextInputType.number),
              SwitchListTile(
                title: const Text('松手自动回中',
                    style: TextStyle(fontSize: 12)),
                value: w.joyReturnCenter,
                dense: true,
                contentPadding: EdgeInsets.zero,
                onChanged: (v) => setState(() => w.joyReturnCenter = v),
              ),
            ],
            SwitchListTile(
              title: const Text('retain 保留消息',
                  style: TextStyle(fontSize: 12)),
              value: w.retain,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => w.retain = v),
            ),
            Row(children: [
              const Text('QoS', style: TextStyle(fontSize: 11)),
              const SizedBox(width: 10),
              for (final q in [0, 1, 2]) ...[
                ChoiceChip(
                  label: Text('$q'),
                  visualDensity: VisualDensity.compact,
                  selected: w.qos == q,
                  onSelected: (_) => setState(() => w.qos = q),
                ),
                const SizedBox(width: 5),
              ],
            ]),
          ],

          if (t == PanelWidgetType.value || isGauge) ...[
            _section(isGauge ? '仪表盘量程' : '显示'),
            _tf('unit', '单位', hint: '°C / % / V / km/h'),
            _tf('decimals', '小数位', type: TextInputType.number),
            if (isGauge) ...[
              Row(children: [
                Expanded(
                    child: _tf('min', '最小', type: TextInputType.number)),
                const SizedBox(width: 8),
                Expanded(
                    child: _tf('max', '最大', type: TextInputType.number)),
              ]),
              _tf('warnAt', '红区起点（留空 = 量程最后 20%）',
                  type: TextInputType.number),
            ],
          ],

          // ---------------- 红外遥控 ----------------
          if (isRemote) ...[
            _section('红外遥控按键'),
            _tf('payload', '发送模板（{code} 换成按键编码）',
                hint: '{"cmd":"send","code":"{code}"}'),
            Row(children: [
              const Text('每行按键数', style: TextStyle(fontSize: 11)),
              const SizedBox(width: 8),
              for (final c in [2, 3, 4, 5]) ...[
                ChoiceChip(
                  label: Text('$c'),
                  visualDensity: VisualDensity.compact,
                  selected: w.remoteCols == c,
                  onSelected: (_) => setState(() => w.remoteCols = c),
                ),
                const SizedBox(width: 5),
              ],
            ]),
            const SizedBox(height: 8),
            Row(children: [
              FilledButton.icon(
                onPressed: _openRemoteEditor,
                icon: const Icon(Icons.apps, size: 16),
                label: Text('编辑按键（${w.remoteButtons.length}）'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const IrLearnScreen()));
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.sensors, size: 16),
                label: const Text('去学习编码'),
              ),
            ]),
            Text(
              '按键可以自己加/改名/换色，编码从「管理 → 红外学习」学，或者直接粘贴 '
              'NEC:0x20DF10EF 这种字符串。点按键会按上面的模板发到「发布主题」。',
              style: TextStyle(
                  fontSize: 10,
                  height: 1.5,
                  color: cs.onSurface.withOpacity(0.55)),
            ),
          ],

          // ---------------- 单个红外按钮 ----------------
          if (isIrBtn) ...[
            _section('红外按钮'),
            _tf('irCode', '红外编码（点按钮时发送）',
                hint: 'NEC:0x20DF10EF 或 RAW:9000,4500,...'),
            _tf('irHoldMs', '长按时长（毫秒，留空=不支持长按）',
                hint: '如 2000；只有投影仪开机这类要长按的键才填'),
            Row(children: [
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => IrLearnScreen(
                                onLearned: (c) {
                                  w.irCode = c;
                                  _c['irCode']!.text = c;
                                  if (mounted) setState(() {});
                                },
                              )));
                },
                icon: const Icon(Icons.sensors, size: 16),
                label: const Text('去学习编码'),
              ),
              const SizedBox(width: 8),
              if (w.irCode.trim().isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () {
                    w.irCode = '';
                    _c['irCode']!.text = '';
                    setState(() {});
                  },
                  icon: const Icon(Icons.clear, size: 16),
                  label: const Text('清除编码'),
                ),
            ]),
            Text(
              '点这个按钮会按「发布主题」+「发送模板」把上面的编码发出去；'
              '面板上长按按钮也能直接学习。模板里 {code} 会被本编码替换。'
              '「长按时长」留空 = 普通轻点（只发 1 帧）；填 2000 = 按住 2 秒，'
              '适合投影仪开机这种必须长按的设备。',
              style: TextStyle(
                  fontSize: 10,
                  height: 1.5,
                  color: cs.onSurface.withOpacity(0.55)),
            ),
          ],

          if (widget.existing != null) ...[
            _section('位置'),
            Row(children: [
              OutlinedButton.icon(
                onPressed: () => _moveToPage(copy: false),
                icon: const Icon(Icons.drive_file_move_outline, size: 16),
                label: const Text('移到其他页面'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () => _moveToPage(copy: true),
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: const Text('复制到其他页面'),
              ),
            ]),
            Text('整页整理时用：把这一块搬到别的房间页面，不用重新配一遍。',
                style: TextStyle(
                    fontSize: 10,
                    color: cs.onSurface.withOpacity(0.55))),
          ],

          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save, size: 17),
            label: const Text('保存控件'),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  /// 打开按键编辑器（改名字/编码/颜色、增删按键）
  Future<void> _openRemoteEditor() async {
    _collect();
    final res = await Navigator.push<PanelWidget>(
      context,
      MaterialPageRoute(builder: (_) => RemoteEditScreen(w)),
    );
    if (res != null && mounted) {
      setState(() {
        w.remoteButtons = res.remoteButtons;
        w.remoteCols = res.remoteCols;
        w.h = res.h;
      });
    }
  }

  /// 把控件移到 / 复制到另一个页面
  Future<void> _moveToPage({required bool copy}) async {
    final store = Provider.of<AppStore>(context, listen: false);
    _collect();
    final me = widget.existing;
    final targets = <int>[];
    for (int i = 0; i < store.pages.length; i++) {
      if (i != store.currentPage) targets.add(i);
    }
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('只有一个页面，先在面板顶栏加一个页面再搬')));
      return;
    }
    final pick = await showModalBottomSheet<int>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text('${copy ? '复制' : '移动'}到哪个页面？',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final i in targets)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.dashboard_outlined, size: 20),
                      title: Text(store.pages[i].name,
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(
                          store.pages[i].cat.trim().isEmpty
                              ? '未分类'
                              : store.pages[i].cat,
                          style: const TextStyle(fontSize: 10)),
                      onTap: () => Navigator.pop(ctx, i),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (pick == null || !mounted) return;
    if (copy) {
      final c = PanelWidget.fromJson(w.toJson());
      c.id = 'w${DateTime.now().microsecondsSinceEpoch}';
      store.addWidgetToPage(pick, c);
    } else if (me != null) {
      store.updateWidget(me, w);
      store.moveWidgetToPage(w, pick);
    }
    if (!mounted) return;
    Navigator.pop(context); // 回面板
    store.switchPage(pick);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(milliseconds: 1600),
      content: Text('已${copy ? '复制' : '移动'}到「${store.pages[pick].name}」'),
    ));
  }

  /// 一行颜色选择（用于按钮常态/按下、开关开/关）
  Widget _colorRow(String label, int cur, ValueChanged<int> onSet) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GestureDetector(
                onTap: () => onSet(0),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cur == 0
                        ? cs.primary.withOpacity(0.15)
                        : cs.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: cur == 0
                            ? cs.primary
                            : cs.outline.withOpacity(0.4)),
                  ),
                  child: Text('默认',
                      style: TextStyle(
                          fontSize: 10,
                          color: cur == 0 ? cs.primary : cs.onSurface)),
                ),
              ),
              for (final c in kPalette)
                GestureDetector(
                  onTap: () => onSet(c.value),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: cur == c.value
                          ? Border.all(color: Colors.white, width: 2.2)
                          : null,
                    ),
                    child: cur == c.value
                        ? const Icon(Icons.check, size: 13, color: Colors.white)
                        : null,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _seriesCard(int i) {
    final s = w.series[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(width: 12, height: 12, color: Color(s.color)),
              const SizedBox(width: 7),
              Text('线 ${i + 1}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.bold)),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => w.series.removeAt(i)),
                child: const Icon(Icons.delete_outline,
                    size: 17, color: Colors.red),
              ),
            ]),
            const SizedBox(height: 7),
            TextField(
              controller: TextEditingController(text: s.label)
                ..selection = TextSelection.collapsed(offset: s.label.length),
              onChanged: (v) => s.label = v,
              decoration: const InputDecoration(
                  labelText: '图例名称', isDense: true, border: OutlineInputBorder()),
              style: const TextStyle(fontSize: 11),
            ),
            const SizedBox(height: 7),
            TextField(
              controller: TextEditingController(text: s.topic)
                ..selection = TextSelection.collapsed(offset: s.topic.length),
              onChanged: (v) => s.topic = v,
              decoration: const InputDecoration(
                  labelText: '订阅主题', isDense: true, border: OutlineInputBorder()),
              style: const TextStyle(fontSize: 11),
            ),
            const SizedBox(height: 7),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: TextEditingController(text: s.jsonPath)
                    ..selection =
                        TextSelection.collapsed(offset: s.jsonPath.length),
                  onChanged: (v) => s.jsonPath = v,
                  decoration: const InputDecoration(
                      labelText: 'JSON路径',
                      isDense: true,
                      border: OutlineInputBorder()),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: TextEditingController(text: s.unit)
                    ..selection = TextSelection.collapsed(offset: s.unit.length),
                  onChanged: (v) => s.unit = v,
                  decoration: const InputDecoration(
                      labelText: '单位',
                      isDense: true,
                      border: OutlineInputBorder()),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ]),
            const SizedBox(height: 7),
            const Text('颜色', style: TextStyle(fontSize: 10)),
            const SizedBox(height: 5),
            Wrap(
              spacing: 6,
              children: [
                for (final c in kPalette)
                  GestureDetector(
                    onTap: () => setState(() => s.color = c.value),
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: s.color == c.value
                            ? Border.all(color: Colors.white, width: 2)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              title: const Text('自动缩放 Y 轴',
                  style: TextStyle(fontSize: 11)),
              value: s.autoRange,
              dense: true,
              contentPadding: EdgeInsets.zero,
              onChanged: (v) => setState(() => s.autoRange = v),
            ),
            if (!s.autoRange)
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: TextEditingController(
                        text: s.min.toStringAsFixed(0))
                      ..selection = TextSelection.collapsed(
                          offset: s.min.toStringAsFixed(0).length),
                    onChanged: (v) => s.min = double.tryParse(v) ?? 0,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: '下限',
                        isDense: true,
                        border: OutlineInputBorder()),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: TextEditingController(
                        text: s.max.toStringAsFixed(0))
                      ..selection = TextSelection.collapsed(
                          offset: s.max.toStringAsFixed(0).length),
                    onChanged: (v) => s.max = double.tryParse(v) ?? 100,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: '上限',
                        isDense: true,
                        border: OutlineInputBorder()),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _ruleCard(int i) {
    final r = w.rules[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 7),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: TextEditingController(text: r.match)
                  ..selection =
                      TextSelection.collapsed(offset: r.match.length),
                onChanged: (v) => r.match = v,
                decoration: const InputDecoration(
                    labelText: '值 / *',
                    isDense: true,
                    border: OutlineInputBorder()),
                style: const TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              flex: 3,
              child: TextField(
                controller: TextEditingController(text: r.text)
                  ..selection =
                      TextSelection.collapsed(offset: r.text.length),
                onChanged: (v) => r.text = v,
                decoration: const InputDecoration(
                    labelText: '显示文案 {v}',
                    isDense: true,
                    border: OutlineInputBorder()),
                style: const TextStyle(fontSize: 11),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => _pickRuleColor(r),
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: r.color == 0
                      ? Theme.of(context).colorScheme.primary
                      : Color(r.color),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white54),
                ),
              ),
            ),
            GestureDetector(
              onTap: () => setState(() => w.rules.removeAt(i)),
              child: const Icon(Icons.close, size: 16, color: Colors.red),
            ),
          ],
        ),
      ),
    );
  }

  void _pickRuleColor(ValueRule r) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('选颜色'),
        content: Wrap(
          spacing: 8,
          children: [
            for (final c in kPalette)
              GestureDetector(
                onTap: () {
                  setState(() => r.color = c.value);
                  Navigator.pop(context);
                },
                child: Container(
                    width: 34,
                    height: 34,
                    decoration:
                        BoxDecoration(color: c, shape: BoxShape.circle)),
              ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () {
                setState(() => r.color = 0);
                Navigator.pop(context);
              },
              child: const Text('默认色')),
        ],
      ),
    );
  }
}
