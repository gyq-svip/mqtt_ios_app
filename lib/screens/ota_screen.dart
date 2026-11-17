// 手机端固件升级页：选一个 .bin → POST 到 http://<设备IP>/up/update
// 设备侧接口（ESP32 / ESP8266 统一）：
//   GET  /up          升级页（浏览器也能用）
//   POST /up/update   multipart/form-data，字段名 firmware
// 上传完成设备会自己重启，页面随后轮询设备是否回来。
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 固件指纹：bin 里带明文版本串，据此判断这份文件该刷到哪种设备上
class FwInfo {
  final String title; // 人看的名字
  final String chip; // ESP32 / ESP8266
  final String kind; // ir / esp01 / key / broker
  const FwInfo(this.title, this.chip, this.kind);
}

class OtaScreen extends StatefulWidget {
  final String deviceName;
  final String deviceId;
  final String ip;
  final String ver;
  final String typeLabel;
  final String deviceType;

  const OtaScreen({
    super.key,
    required this.deviceName,
    required this.deviceId,
    required this.ip,
    this.ver = '',
    this.typeLabel = '',
    this.deviceType = '',
  });

  @override
  State<OtaScreen> createState() => _OtaScreenState();
}

class _OtaScreenState extends State<OtaScreen> {
  Uint8List? _bytes;
  String _fileName = '';
  bool _uploading = false;
  bool _rebooting = false;
  double _progress = 0;
  String _message = '';
  bool _ok = false;
  FwInfo? _fw; // 选中的 bin 是哪种设备的固件

  String get _base => 'http://${widget.ip}';

  /// 扫描 bin 里的版本串判断固件归属。只扫前 1.6MB，够覆盖所有 ESP bin。
  static FwInfo? detectFirmware(Uint8List b) {
    if (b.length < 32 * 1024) return null;
    final end = b.length < 1600000 ? b.length : 1600000;
    final s = String.fromCharCodes(b, 0, end);
    if (s.contains('IRTest32-')) {
      return const FwInfo('红外网关固件（ESP32）', 'ESP32', 'ir');
    }
    if (s.contains('IRTest8266-')) {
      return const FwInfo('红外网关固件（ESP8266）', 'ESP8266', 'ir');
    }
    if (s.contains('ESP01-Bridge-OTA')) {
      return const FwInfo('ESP-01 透传桥固件', 'ESP8266', 'esp01');
    }
    if (s.contains('KFB-8Key-')) {
      return const FwInfo('八键节点固件', 'ESP8266', 'key');
    }
    if (s.contains('MQTTBroker-')) {
      return const FwInfo('MQTT 网关固件', 'ESP32', 'broker');
    }
    return null;
  }

  String get _expectKind {
    switch (widget.deviceType) {
      case 'ir-gateway':
        return 'ir';
      case 'esp01-bridge':
        return 'esp01';
      case 'key-node':
        return 'key';
      case 'mqtt-broker':
        return 'broker';
      default:
        return '';
    }
  }

  /// 从当前固件版本串推断这台设备的芯片
  String get _devChip {
    final v = widget.ver;
    if (v.contains('IRTest32')) return 'ESP32';
    if (v.contains('IRTest8266')) return 'ESP8266';
    if (v.contains('ESP01-Bridge')) return 'ESP8266';
    if (v.contains('KFB-8Key')) return 'ESP8266';
    if (v.contains('MQTTBroker')) return 'ESP32';
    return '';
  }

  /// 非空表示选错了固件，禁止上传
  String? get _mismatch {
    final f = _fw;
    if (f == null) return null;
    final ek = _expectKind;
    if (ek.isNotEmpty && f.kind != ek) {
      return '固件不匹配：选的是「${f.title}」，但这台是「${widget.typeLabel.isEmpty ? widget.deviceType : widget.typeLabel}」';
    }
    final dc = _devChip;
    if (dc.isNotEmpty && f.chip != dc) {
      return '芯片不匹配：文件是 ${f.chip} 的固件，这台是 $dc，刷了会起不来';
    }
    return null;
  }

  Future<void> _pick() async {
    try {
      // iOS 的文件选择器按 UTType 过滤，.bin 不是系统注册类型，
      // 用 FileType.custom 会直接打不开（甚至闪退），所以 iOS 走 FileType.any。
      final isIOS = Platform.isIOS;
      final r = await FilePicker.platform.pickFiles(
        type: isIOS ? FileType.any : FileType.custom,
        allowedExtensions: isIOS ? null : const ['bin'],
        withData: true,
      );
      if (r == null || r.files.isEmpty) return;
      final f = r.files.first;
      final data = f.bytes;
      if (data == null) {
        _toast('读不到文件内容，换一个文件试试');
        return;
      }
      // ESP32/ESP8266 的 app 固件都以 0xE9 开头，别的文件刷进去必砖
      if (data.length < 32 * 1024 || data[0] != 0xE9) {
        _toast('这不是 ESP 固件（应以 0xE9 开头），别刷');
        return;
      }
      // 靠 bin 里的版本串认设备型号，选错直接拒
      final info = detectFirmware(data);
      if (info == null) {
        _toast('认不出固件类型。本 App 只刷：IRTest32 / IRTest8266 / ESP01-Bridge / KFB-8Key / MQTTBroker');
        return;
      }
      setState(() {
        _bytes = data;
        _fileName = f.name;
        _fw = info;
        _message = '';
        _ok = false;
        _progress = 0;
      });
      final mm = _mismatch;
      if (mm != null) _toast(mm);
    } catch (e) {
      _toast('选择文件失败：$e');
    }
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(s), duration: const Duration(seconds: 2)));
  }

  Future<void> _upload() async {
    final bytes = _bytes;
    if (bytes == null || bytes.isEmpty) {
      _toast('先选一个 .bin 固件');
      return;
    }
    final mm = _mismatch;
    if (mm != null) {
      _toast(mm);
      return;
    }
    setState(() {
      _uploading = true;
      _progress = 0;
      _ok = false;
      _message = '正在连接 ${widget.ip} …';
    });

    final boundary = '----ESPOTA${DateTime.now().microsecondsSinceEpoch}';
    final name = _fileName.isEmpty ? 'firmware.bin' : _fileName;
    final head = utf8.encode(
        '--$boundary\r\n'
        'Content-Disposition: form-data; name="firmware"; filename="$name"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n');
    final tail = utf8.encode('\r\n--$boundary--\r\n');
    final total = head.length + bytes.length + tail.length;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    var sent = 0;
    var closedByDevice = false;
    try {
      final req = await client.postUrl(Uri.parse('$_base/up/update'));
      req.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
      req.headers.contentLength = total;

      req.add(head);
      sent = head.length;
      const chunk = 8 * 1024;
      for (int i = 0; i < bytes.length; i += chunk) {
        final end = (i + chunk < bytes.length) ? i + chunk : bytes.length;
        req.add(bytes.sublist(i, end));
        sent += end - i;
        if (mounted) {
          setState(() {
            _progress = sent / total;
            _message = '正在上传 ${(sent / 1024).toStringAsFixed(0)} / '
                '${(bytes.length / 1024).toStringAsFixed(0)} KB';
          });
        }
        await req.flush().timeout(const Duration(seconds: 15));
      }
      req.add(tail);
      sent += tail.length;
      setState(() => _message = '校验并写入 Flash…');

      final resp = await req.close().timeout(const Duration(seconds: 60));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode == 200) {
        setState(() => _progress = 1);
        await _waitReboot();
      } else {
        setState(() {
          _ok = false;
          _message = '设备返回 ${resp.statusCode}：${_short(body)}';
        });
      }
    } on SocketException catch (e) {
      // 上传完最后一段后设备就重启了，连接被掐断是正常现象
      if (sent >= total - tail.length) {
        closedByDevice = true;
        await _waitReboot();
      } else {
        setState(() {
          _ok = false;
          _message = '连不上 ${widget.ip}：${e.osError?.message ?? e.message}\n'
              '确认手机和设备在同一个 WiFi，且设备有 IP（/up 能打开）。';
        });
      }
    } catch (e) {
      setState(() {
        _ok = false;
        _message = closedByDevice ? '上传完成，但读回执超时' : '升级失败：$e';
      });
    } finally {
      client.close(force: true);
      if (mounted) setState(() => _uploading = false);
    }
  }

  String _short(String s) {
    final t = s.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 160 ? '${t.substring(0, 160)}…' : (t.isEmpty ? '无内容' : t);
  }

  /// 设备升级完会重启，轮询直到它重新提供网页
  Future<void> _waitReboot() async {
    setState(() {
      _rebooting = true;
      _ok = true;
      _progress = 1;
      _message = '固件已写入，设备正在重启…';
    });
    for (int i = 0; i < 40; i++) {
      await Future.delayed(const Duration(milliseconds: 1500));
      final up = await _probe();
      if (up != null) {
        setState(() {
          _rebooting = false;
          _ok = true;
          _message = '升级完成，设备已重新上线${up.isEmpty ? '' : '\n$up'}';
        });
        return;
      }
      if (!mounted) return;
      setState(() => _message = '固件已写入，等待设备重启…（${(i + 1) * 1.5 ~/ 1}s）');
    }
    setState(() {
      _rebooting = false;
      _ok = false;
      _message = '上传完成，但 60 秒内没等到设备上线。\n'
          '稍等一会儿回设备列表点刷新；若一直不在线，重新上电再看。';
    });
  }

  /// 探活：能打开 /up 就说明设备回来了。返回页面里识别到的版本号（能识别就给）
  Future<String?> _probe() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final req = await c.getUrl(Uri.parse('$_base/up'));
      final resp = await req.close().timeout(const Duration(seconds: 4));
      final body = await resp.transform(utf8.decoder).join();
      if (resp.statusCode != 200) return null;
      final m = RegExp(r'(?:IRTest32|IRTest8266|ESP01-Bridge-OTA|KFB-8Key|MQTTBroker)[-\w.]*')
          .firstMatch(body);
      return m == null ? '' : '当前版本 ${m.group(0)}';
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }

  Future<void> _copyUrl() async {
    await Clipboard.setData(ClipboardData(text: '$_base/up'));
    _toast('已复制 $_base/up');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kb = _bytes == null ? 0.0 : _bytes!.length / 1024;
    return Scaffold(
      appBar: AppBar(title: const Text('固件升级')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.deviceName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  _kv('设备类型', widget.typeLabel.isEmpty ? widget.deviceType : widget.typeLabel),
                  _kv('设备 ID', widget.deviceId),
                  _kv('IP', widget.ip),
                  if (widget.ver.isNotEmpty) _kv('当前版本', widget.ver),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _copyUrl,
                          child: Text('$_base/up',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontFamily: 'monospace',
                                  color: cs.primary)),
                        ),
                      ),
                      IconButton(
                        tooltip: '复制升级地址',
                        icon: const Icon(Icons.copy, size: 15),
                        onPressed: _copyUrl,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: _uploading || _rebooting ? null : _pick,
            icon: const Icon(Icons.folder_open, size: 18),
            label: const Text('选择 .bin 固件'),
          ),
          if (_bytes != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$_fileName  ·  ${kb.toStringAsFixed(1)} KB',
                      style: const TextStyle(fontSize: 12)),
                  if (_fw != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text('识别为 ${_fw!.title} · ${_fw!.chip}',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: _mismatch == null
                                  ? Colors.green
                                  : Colors.red)),
                    ),
                  if (_mismatch != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(_mismatch!,
                          style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.5,
                              color: Colors.red,
                              fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: (_bytes == null || _uploading || _rebooting || _mismatch != null)
                ? null
                : _upload,
            icon: _uploading
                ? const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.system_update_alt, size: 18),
            label: Text(_rebooting ? '等待设备重启…' : '开始升级'),
          ),
          if (_progress > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(value: _progress.clamp(0.0, 1.0), minHeight: 6),
              ),
            ),
          if (_message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _message,
                style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: _ok ? Colors.green : cs.onSurface.withOpacity(0.8)),
              ),
            ),
          const SizedBox(height: 18),
          Text(
            '说明：\n'
            '1. 手机和设备要在同一个 WiFi 下，设备必须已经拿到 IP。\n'
            '2. 上传过程中别断电、别切后台；固件约 0.3~1.2MB，一般 10~30 秒。\n'
            '3. 升完设备自动重启，MQTT 会断十几秒，属正常。\n'
            '4. 只能刷对应型号的固件：ESP8266 用 8266 的 bin，ESP32 用 ESP32 的 bin。',
            style: TextStyle(
                fontSize: 11.5, height: 1.7, color: cs.onSurface.withOpacity(0.6)),
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 62,
                child: Text(k,
                    style: const TextStyle(fontSize: 11, color: Colors.grey))),
            Expanded(
                child: Text(v,
                    style: const TextStyle(
                        fontSize: 11.5, fontFamily: 'monospace'))),
          ],
        ),
      );
}
