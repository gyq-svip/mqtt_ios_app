import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_store.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  runApp(
    ChangeNotifierProvider.value(
      value: store,
      child: const MyApp(),
    ),
  );
  // iOS 关键：首次连接必须等 App 首帧渲染完、进入 active 状态之后再发起。
  // 如果在 runApp 之前就 socket.connect，iOS 14+ 的「本地网络」授权弹窗
  // 出现时 App 还没完全激活，授权经常不生效，之后每次连接都被系统拒绝。
  if (store.config.autoConnect) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 800), () {
        if (!store.connected) store.connect();
      });
    });
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  ThemeData _theme(bool dark) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF26C6DA),
        brightness: dark ? Brightness.dark : Brightness.light,
      ),
    );
    return base.copyWith(
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: dark ? const Color(0xFF0D141B) : null,
      ),
      scaffoldBackgroundColor: dark ? const Color(0xFF0D141B) : const Color(0xFFF4F7F9),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Provider.of<AppStore>(context).darkMode;
    return MaterialApp(
      title: 'MQTT 面板',
      debugShowCheckedModeBanner: false,
      theme: _theme(false),
      darkTheme: _theme(true),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: const HomeScreen(),
    );
  }
}
