import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_store.dart';
import 'screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  if (store.config.autoConnect) {
    store.connect();
  }
  runApp(
    ChangeNotifierProvider.value(
      value: store,
      child: const MyApp(),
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
