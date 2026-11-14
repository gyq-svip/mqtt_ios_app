import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_store.dart';
import 'bg_service.dart';
import 'net_permission.dart';
import 'screens/home_screen.dart';

final GlobalKey<NavigatorState> appNavKey = GlobalKey<NavigatorState>();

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
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await BackgroundService.sync(store.keepAlive);
    await Future.delayed(const Duration(milliseconds: 400));
    // 首次安装（仅 iOS 需要这一步）：主动跑一遍网络访问，把系统的授权弹窗拉起来
    // （之前要用户手动点一次「测试公网」才能连上，就是缺了这一步）
    if (!store.networkPrimed && Platform.isIOS) {
      await firstRunNetworkPrimer(store);
    }
    if (store.config.autoConnect && !store.connected) {
      await Future.delayed(const Duration(milliseconds: 200));
      if (!store.connected) store.connect();
    }
  });
}

/// 首次启动的「网络权限预授权」流程：先解释，再主动发请求，最后给结果。
Future<void> firstRunNetworkPrimer(AppStore store) async {
  final nav = appNavKey.currentState;
  if (nav == null) return;
  final ctx = nav.context;

  final go = await showDialog<bool>(
    context: ctx,
    barrierDismissible: false,
    builder: (dctx) => AlertDialog(
      title: const Text('首次使用：先授权网络'),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('这个 App 要连你局域网里的 MQTT 网关，iOS 必须先给「本地网络」权限。',
                style: TextStyle(fontSize: 13, height: 1.5)),
            SizedBox(height: 10),
            Text(
              '点「立即申请」后 App 会主动发一次网络请求，把系统授权弹窗拉起来：\n'
              '① 弹「允许访问本地网络」→ 点「允许」\n'
              '② 弹「无线局域网与蜂窝数据」→ 点「允许」\n'
              '③ 什么都没弹也正常，可能之前已经授权过',
              style: TextStyle(fontSize: 12, height: 1.6),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dctx, false),
          child: const Text('稍后'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dctx, true),
          child: const Text('立即申请'),
        ),
      ],
    ),
  );
  if (go != true) {
    store.markNetworkPrimed();
    return;
  }
  if (!ctx.mounted) return;

  showDialog<void>(
    context: ctx,
    barrierDismissible: false,
    builder: (_) => const AlertDialog(
      content: Row(
        children: [
          SizedBox(
              width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
          SizedBox(width: 16),
          Expanded(
            child: Text('正在申请网络权限…\n如果弹出「允许访问本地网络」，请点允许',
                style: TextStyle(fontSize: 12, height: 1.5)),
          ),
        ],
      ),
    ),
  );

  final r = await NetPermission.prime(
    host: store.config.host,
    port: store.config.port,
  );

  if (ctx.mounted) Navigator.of(ctx, rootNavigator: true).pop();
  store.markNetworkPrimed();

  if (!ctx.mounted) return;
  await showDialog<void>(
    context: ctx,
    builder: (dctx) => AlertDialog(
      title: Text(r.lan ? '网络已就绪' : '还需要一步'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.summary, style: const TextStyle(fontSize: 13, height: 1.6)),
            const SizedBox(height: 10),
            Text(r.log,
                style: TextStyle(
                    fontSize: 10,
                    height: 1.5,
                    color: Theme.of(dctx).colorScheme.onSurface.withOpacity(0.55))),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dctx),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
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
    final store = Provider.of<AppStore>(context);
    final dark = store.darkMode;
    return MaterialApp(
      title: 'MQTT 面板',
      navigatorKey: appNavKey,
      debugShowCheckedModeBanner: false,
      theme: _theme(false),
      darkTheme: _theme(true),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      // 全局字号缩放：设置里可调，日志/面板/按钮一起放大
      builder: (context, child) {
        final scale = store.uiScale;
        if (scale == 1.0) return child ?? const SizedBox.shrink();
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: const HomeScreen(),
    );
  }
}
