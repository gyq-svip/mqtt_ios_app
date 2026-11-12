import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import '../app_store.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _host;
  late TextEditingController _port;
  late TextEditingController _cid;
  late TextEditingController _user;
  late TextEditingController _pass;

  @override
  void initState() {
    super.initState();
    final c = Provider.of<AppStore>(context, listen: false).config;
    _host = TextEditingController(text: c.host);
    _port = TextEditingController(text: c.port.toString());
    _cid = TextEditingController(text: c.clientId);
    _user = TextEditingController(text: c.username);
    _pass = TextEditingController(text: c.password);
  }

  @override
  Widget build(BuildContext context) {
    final store = Provider.of<AppStore>(context);
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              controller: _host,
              decoration: const InputDecoration(
                  labelText: 'Broker 地址 (IP 或域名，如 192.168.71.89)')),
          TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '端口 (1883)')),
          TextField(
              controller: _cid,
              decoration:
                  const InputDecoration(labelText: 'Client ID (留空自动)')),
          TextField(
              controller: _user,
              decoration: const InputDecoration(
                  labelText: '用户名 (NAS 认证用，局域网可空)')),
          TextField(
              controller: _pass,
              obscureText: true,
              decoration: const InputDecoration(labelText: '密码')),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              store.config.host = _host.text.trim();
              store.config.port = int.tryParse(_port.text.trim()) ?? 1883;
              store.config.clientId = _cid.text.trim();
              store.config.username = _user.text.trim();
              store.config.password = _pass.text.trim();
              store.save();
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('已保存，断开重连后生效')));
            },
            child: const Text('保存配置'),
          ),
          const Divider(height: 30),
          const Text('导入 / 导出配置',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const Text('把下面文本复制备份或发给别人；粘贴他人配置后点导入可一键恢复。',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () async {
              final data = await store.exportJson();
              if (!context.mounted) return;
              Clipboard.setData(ClipboardData(text: data));
              ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('配置已复制到剪贴板')));
            },
            child: const Text('导出配置 (复制到剪贴板)'),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () async {
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              if (data?.text != null) {
                final ok = await store.importJson(data!.text!);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? '导入成功' : '导入失败，格式错误')));
              }
            },
            child: const Text('从剪贴板导入'),
          ),
          const Divider(height: 30),
          ElevatedButton(
            onPressed: () => store.connect(),
            child: const Text('立即连接'),
          ),
        ],
      ),
    );
  }
}
