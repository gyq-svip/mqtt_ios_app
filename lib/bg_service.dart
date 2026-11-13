// 后台常驻：Android 用前台服务把进程保住；iOS 系统不允许长连接常驻，
// 只能提示用户（切后台一段时间后连接会断，回到前台会自动重连）。
import 'dart:io';
import 'package:flutter/services.dart';

class BackgroundService {
  static const MethodChannel _ch = MethodChannel('mqtt_panel/keepalive');
  static bool _running = false;

  static bool get running => _running;
  static bool get supported => Platform.isAndroid;

  /// 开/关后台常驻，返回实际状态
  static Future<bool> setEnabled(bool on) async {
    if (!Platform.isAndroid) return false;
    try {
      final r = await _ch.invokeMethod<bool>(on ? 'start' : 'stop');
      _running = r ?? on;
    } catch (e) {
      _running = false;
    }
    return _running;
  }

  /// 启动时把上次保存的开关状态同步给系统
  static Future<void> sync(bool on) async {
    if (!Platform.isAndroid) return;
    try {
      final r = await _ch.invokeMethod<bool>(on ? 'start' : 'stop');
      _running = r ?? on;
    } catch (_) {
      _running = false;
    }
  }
}
