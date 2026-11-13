// 定时任务 / 场景的编辑页
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_store.dart';
import '../models.dart';

// ---------------- 定时任务 ----------------
class TaskEditScreen extends StatefulWidget {
  /// null = 新建
  final ScheduledTask? existing;

  const TaskEditScreen({super.key, this.existing});

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  late ScheduledTask t;
  late TextEditingController _name;
  late TextEditingController _topic;
  late TextEditingController _payload;

  @override
  void initState() {
    super.initState();
    t = widget.existing != null
        ? ScheduledTask.fromJson(widget.existing!.toJson())
        : ScheduledTask(id: 'tk${DateTime.now().microsecondsSinceEpoch}');
    _name = TextEditingController(text: t.name);
    _topic = TextEditingController(text: t.topic);
    _payload = TextEditingController(text: t.payload);
  }

  @override
  void dispose() {
    _name.dispose();
    _topic.dispose();
    _payload.dispose();
    super.dispose();
  }

  String get _timeText =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: t.hour, minute: t.minute),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        t.hour = picked.hour;
        t.minute = picked.minute;
      });
    }
  }

  void _save() {
    t.name = _name.text.trim().isEmpty ? _timeText : _name.text.trim();
    t.topic = _topic.text.trim();
    t.payload = _payload.text;
    final store = Provider.of<AppStore>(context, listen: false);
    if (widget.existing == null) {
      store.addTask(t);
    } else {
      store.updateTask(widget.existing!, t);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    final cs = Theme.of(context).colorScheme;
    final useScene = t.sceneId.isNotEmpty || store.scenes.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '新建定时任务' : '编辑定时任务'),
        actions: [TextButton(onPressed: _save, child: const Text('保存'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: '名字（如：客厅灯晚上开）',
                hintText: '不填就用时间',
                isDense: true,
                border: OutlineInputBorder()),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(Icons.schedule, color: cs.primary),
              title: const Text('执行时间', style: TextStyle(fontSize: 12)),
              trailing: Text(_timeText,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: cs.primary)),
              onTap: _pickTime,
            ),
          ),
          const SizedBox(height: 4),
          Text('重复', style: TextStyle(fontSize: 11, color: cs.onSurface)),
          const SizedBox(height: 5),
          Wrap(
            spacing: 5,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('每天', style: TextStyle(fontSize: 10)),
                visualDensity: VisualDensity.compact,
                selected: t.weekdays.isEmpty,
                onSelected: (_) => setState(() => t.weekdays.clear()),
              ),
              for (int d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(kWeekdayShort[d - 1],
                      style: const TextStyle(fontSize: 10)),
                  visualDensity: VisualDensity.compact,
                  selected: t.weekdays.contains(d),
                  onSelected: (v) => setState(() {
                    if (v) {
                      if (!t.weekdays.contains(d)) t.weekdays.add(d);
                    } else {
                      t.weekdays.remove(d);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text('到点做什么', style: TextStyle(fontSize: 11, color: cs.onSurface)),
          const SizedBox(height: 6),
          if (store.scenes.isNotEmpty)
            Column(
              children: [
                for (final s in store.scenes)
                  RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: s.id,
                    groupValue: t.sceneId,
                    title: Text('场景：${s.name}',
                        style: const TextStyle(fontSize: 12)),
                    subtitle: Text('${s.steps.length} 步',
                        style: const TextStyle(fontSize: 10)),
                    onChanged: (v) => setState(() {
                      t.sceneId = v ?? '';
                      if (t.sceneId.isNotEmpty) {
                        _name.text = _name.text.isEmpty
                            ? s.name
                            : _name.text;
                      }
                    }),
                  ),
                RadioListTile<String>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: '',
                  groupValue: t.sceneId,
                  title: const Text('直接发一条消息',
                      style: TextStyle(fontSize: 12)),
                  onChanged: (_) => setState(() => t.sceneId = ''),
                ),
              ],
            ),
          if (!useScene || t.sceneId.isEmpty) ...[
            const SizedBox(height: 6),
            TextField(
              controller: _topic,
              decoration: const InputDecoration(
                  labelText: '发布主题',
                  hintText: 'cmd/relay1',
                  isDense: true,
                  border: OutlineInputBorder()),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _payload,
              decoration: const InputDecoration(
                  labelText: '发送内容',
                  hintText: 'JDQaon',
                  isDense: true,
                  border: OutlineInputBorder()),
              style: const TextStyle(fontSize: 12),
            ),
          ],
          if (store.scenes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('想一次干几件事？先到「场景」里建一个（比如关灯+关空调），这里就能选它。',
                  style: TextStyle(
                      fontSize: 10, color: cs.onSurface.withOpacity(0.55))),
            ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('启用', style: TextStyle(fontSize: 12)),
            value: t.enabled,
            onChanged: (v) => setState(() => t.enabled = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check, size: 17),
            label: const Text('保存'),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

// ---------------- 场景 ----------------
class SceneEditScreen extends StatefulWidget {
  final Scene? existing;

  const SceneEditScreen({super.key, this.existing});

  @override
  State<SceneEditScreen> createState() => _SceneEditScreenState();
}

class _StepCtl {
  final TextEditingController topic;
  final TextEditingController payload;
  final TextEditingController delay;
  _StepCtl(ActionStep? st)
      : topic = TextEditingController(text: st?.topic ?? ''),
        payload = TextEditingController(text: st?.payload ?? ''),
        delay = TextEditingController(
            text: (st?.delayMs ?? 0) == 0 ? '' : '${st!.delayMs}');
  void dispose() {
    topic.dispose();
    payload.dispose();
    delay.dispose();
  }
}

class _SceneEditScreenState extends State<SceneEditScreen> {
  late Scene s;
  late TextEditingController _name;
  final List<_StepCtl> _steps = [];

  @override
  void initState() {
    super.initState();
    s = widget.existing != null
        ? Scene.fromJson(widget.existing!.toJson())
        : Scene(id: 'sc${DateTime.now().microsecondsSinceEpoch}');
    _name = TextEditingController(text: s.name);
    for (final st in s.steps) {
      _steps.add(_StepCtl(st));
    }
    if (_steps.isEmpty) _addStep();
  }

  void _addStep() => setState(() => _steps.add(_StepCtl(null)));

  @override
  void dispose() {
    _name.dispose();
    for (final e in _steps) {
      e.dispose();
    }
    super.dispose();
  }

  void _save() {
    s.name = _name.text.trim().isEmpty ? '新场景' : _name.text.trim();
    s.steps = [
      for (final e in _steps)
        if (e.topic.text.trim().isNotEmpty)
          ActionStep(
            topic: e.topic.text.trim(),
            payload: e.payload.text,
            delayMs: int.tryParse(e.delay.text.trim()) ?? 0,
          ),
    ];
    final store = Provider.of<AppStore>(context, listen: false);
    if (widget.existing == null) {
      store.addScene(s);
    } else {
      store.updateScene(widget.existing!, s);
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '新建场景' : '编辑场景'),
        actions: [TextButton(onPressed: _save, child: const Text('保存'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(
                labelText: '场景名（如：回家 / 看电影）',
                isDense: true,
                border: OutlineInputBorder()),
            style: const TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          Text('按顺序发这些消息（延时从上一动作算起，可留空）',
              style: TextStyle(fontSize: 11, color: cs.onSurface)),
          const SizedBox(height: 6),
          for (int i = 0; i < _steps.length; i++) _stepCard(i),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _addStep,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('加一步'),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check, size: 17),
            label: const Text('保存场景'),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _stepCard(int i) {
    final e = _steps[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
        child: Column(
          children: [
            Row(children: [
              CircleAvatar(
                radius: 9,
                child: Text('${i + 1}', style: const TextStyle(fontSize: 9)),
              ),
              const Spacer(),
              if (_steps.length > 1)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 15, color: Colors.red),
                  tooltip: '删除这一步',
                  onPressed: () => setState(() {
                    _steps.removeAt(i).dispose();
                  }),
                ),
            ]),
            TextField(
              controller: e.topic,
              decoration: const InputDecoration(
                  labelText: '主题', hintText: 'cmd/relay1',
                  isDense: true, border: OutlineInputBorder()),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 7),
            Row(children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: e.payload,
                  decoration: const InputDecoration(
                      labelText: '内容', hintText: 'JDQaon',
                      isDense: true, border: OutlineInputBorder()),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: e.delay,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: '延时(ms)', hintText: '0',
                      isDense: true, border: OutlineInputBorder()),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
