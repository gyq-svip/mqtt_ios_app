/// 本地持久化（shared_preferences）。整份配置存一个 JSON 字段。
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class AppStorage {
  static const _key = 'mqtt_app_config_v1';

  static Future<Map<String, dynamic>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString(_key);
    if (s == null) return {};
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(data));
  }
}
