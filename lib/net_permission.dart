// 网络权限「预授权」：
// iOS 14+ 访问局域网（192.168.x.x）要「本地网络」授权，而这个弹窗只在
// App **真正发起一次局域网连接** 时才出现。之前的问题就是：用户装完直接点连接，
// 第一次连接被系统吞掉，权限也没落到 App 上，于是怎么点都失败；
// 反而是随手点一下「公网测试」之后突然就能连了。
//
// 所以首次启动主动跑一遍：① 公网 HTTP（把系统的网络访问拉起来）
//                        ② 局域网 TCP（把「本地网络」授权弹窗拉起来）
// 两步都失败也不阻塞使用，只是记录结果给设置页显示。
import 'dart:async';
import 'dart:io';

class NetPrimeResult {
  final bool internet; // 公网是否可达
  final bool lan; // 局域网 broker 是否可达
  final String host;
  final int port;
  final String log;

  const NetPrimeResult({
    required this.internet,
    required this.lan,
    required this.host,
    required this.port,
    required this.log,
  });

  /// 给界面看的一句话结论
  String get summary {
    if (lan) {
      return '✓ 局域网已连通（$host:$port），网络权限正常，可以直接连 Broker';
    }
    if (internet) {
      return '公网能通，但局域网 $host:$port 连不上：\n'
          '大概率是「本地网络」授权还没落到本 App。\n'
          '① 设置 → 隐私与安全性 → 本地网络 → 本 App 关一次再打开\n'
          '② 杀掉 App 后台重开，再回这里点「申请网络权限」\n'
          '③ 仍不行就删掉 App、重启手机、重装后首次打开点「允许」';
    }
    return '公网和局域网都不通：\n'
        '① 确认手机已连 WiFi（别只开蜂窝）\n'
        '② 设置 → 隐私与安全性 → 本地网络 → 本 App 打开\n'
        '③ 开启飞行模式再关闭，然后点「申请网络权限」重试';
  }
}

class NetPermission {
  /// 主动跑一遍网络访问。host/port 为空时只测公网。
  static Future<NetPrimeResult> prime({
    String? host,
    int? port,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final sb = StringBuffer();
    var internet = false;
    var lan = false;

    // ---- ① 公网 HTTP：这一步触发 iOS 的「无线局域网/蜂窝」访问 ----
    const urls = [
      'http://connectivitycheck.gstatic.com/generate_204',
      'http://www.baidu.com/',
      'http://connect.rom.miui.com/generate_204',
    ];
    for (final u in urls) {
      HttpClient? c;
      try {
        c = HttpClient()..connectionTimeout = timeout;
        final req = await c.getUrl(Uri.parse(u)).timeout(timeout);
        final res = await req.close().timeout(timeout);
        await res.drain<void>().timeout(timeout);
        final code = res.statusCode;
        c.close(force: true);
        if (code >= 200 && code < 500) {
          internet = true;
          sb.writeln('✓ 公网访问正常（$u → $code）');
          break;
        }
        sb.writeln('· 公网 $u 返回 $code');
      } catch (e) {
        sb.writeln('· 公网 $u 失败：$e');
      } finally {
        try {
          c?.close(force: true);
        } catch (_) {}
      }
    }

    // ---- ② 局域网 TCP：这一步触发 iOS 的「本地网络」授权弹窗 ----
    if (host != null && host.trim().isNotEmpty && port != null && port > 0) {
      final h = host.trim();
      final sw = Stopwatch()..start();
      Socket? s;
      try {
        s = await Socket.connect(h, port, timeout: timeout);
        sw.stop();
        lan = true;
        sb.writeln('✓ 局域网 $h:$port 已连通（${sw.elapsedMilliseconds} ms）');
      } catch (e) {
        sw.stop();
        sb.writeln('· 局域网 $h:$port 失败（${sw.elapsedMilliseconds} ms）：$e');
      } finally {
        try {
          s?.destroy();
        } catch (_) {}
      }
    }

    return NetPrimeResult(
      internet: internet,
      lan: lan,
      host: host ?? '',
      port: port ?? 0,
      log: sb.toString().trim(),
    );
  }
}
