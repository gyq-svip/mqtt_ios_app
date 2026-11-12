// 网络诊断工具：
// 1) 本机 IP
// 2) TCP 端口探测（区分 errno）
// 3) 局域网 /24 扫描找 MQTT broker（顺便验证本地网络权限是否生效）
// 4) 公网 broker 真实 MQTT 握手测试（证明 App 协议栈正常，问题只在局域网授权）
//
// 为什么要这几步：iOS 14+ 访问 192.168.x.x 这类私有地址必须拿到「本地网络」
// 授权，否则 socket 直接被系统打回（常见 errno 65/51，而不是 1）。
// 把「权限」「网段」「broker 没起」三种原因分开，一次就能定位。
import 'dart:async';
import 'dart:io';

import 'models.dart';
import 'mqtt_service.dart';

/// 一次探测的结果
class ProbeResult {
  final bool ok;
  final String text;
  final int? errno;
  const ProbeResult(this.ok, this.text, {this.errno});
}

/// 扫描命中的一个地址
class ScanHit {
  final String ip;
  final int port;
  const ScanHit(this.ip, this.port);
  String get label => '$ip:$port';
}

/// 局域网扫描结果
class ScanResult {
  /// 开放了目标端口的地址
  final List<ScanHit> hits;

  /// 给用户看的一句话结论
  final String summary;

  /// errno 分布（诊断权限问题用）
  final Map<int, int> errnoCount;

  const ScanResult(this.hits, this.summary, this.errnoCount);
}

class NetDiag {
  /// 本机局域网 IPv4（去掉回环和 169.254 自动地址）
  static Future<List<String>> localIps() async {
    try {
      final list = await NetworkInterface.list(
          type: InternetAddressType.IPv4, includeLoopback: false);
      final out = <String>[];
      for (final i in list) {
        for (final a in i.addresses) {
          if (a.address.startsWith('169.254.')) continue;
          out.add(a.address);
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// 直连 TCP 测试（绕过 MQTT 协议）
  static Future<ProbeResult> tcpProbe(String host, int port,
      {Duration timeout = const Duration(seconds: 4)}) async {
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      sw.stop();
      try {
        s.destroy();
      } catch (_) {}
      return ProbeResult(
          true, '✓ TCP 可达 $host:$port（${sw.elapsedMilliseconds} ms）');
    } on SocketException catch (e) {
      sw.stop();
      final code = e.osError?.errorCode;
      return ProbeResult(
        false,
        '✗ TCP 失败 $host:$port：${e.osError?.message ?? e.message}'
        '（errno ${code ?? '?'}，${sw.elapsedMilliseconds} ms）',
        errno: code,
      );
    } catch (e) {
      return ProbeResult(false, '✗ TCP 失败 $host:$port：$e');
    }
  }

  /// 扫描手机所在 /24 网段，找开放指定端口的设备。
  /// 全部地址都在极短时间内被拒（errno 65/51/1）→ 基本可断定本地网络权限没生效。
  static Future<ScanResult> scanSubnet({
    Set<int> ports = const {1883},
    Duration timeout = const Duration(milliseconds: 400),
    int concurrency = 64,
  }) async {
    final ips = await localIps();
    final prefixes = <String>{};
    for (final ip in ips) {
      final p = ip.split('.');
      if (p.length == 4) prefixes.add('${p[0]}.${p[1]}.${p[2]}');
    }
    prefixes.removeWhere((p) =>
        p.startsWith('127.') || p.startsWith('169.254.') || p == '0.0.0');
    if (prefixes.isEmpty) {
      return const ScanResult([], '没取到局域网 IP：手机可能没连 WiFi', {});
    }

    final mine = ips.toSet();
    final targets = <ScanHit>[];
    for (final pre in prefixes) {
      for (var i = 1; i <= 254; i++) {
        final ip = '$pre.$i';
        if (mine.contains(ip)) continue;
        for (final port in ports) {
          targets.add(ScanHit(ip, port));
        }
      }
    }

    final hits = <ScanHit>[];
    final errno = <int, int>{};
    final sw = Stopwatch()..start();
    var idx = 0;

    Future<void> worker() async {
      while (idx < targets.length) {
        final t = targets[idx];
        idx++;
        try {
          final s = await Socket.connect(t.ip, t.port, timeout: timeout);
          try {
            s.destroy();
          } catch (_) {}
          hits.add(t);
        } on SocketException catch (e) {
          final c = e.osError?.errorCode ?? -1;
          errno[c] = (errno[c] ?? 0) + 1;
        } catch (_) {}
      }
    }

    await Future.wait(List.generate(concurrency, (_) => worker()));
    sw.stop();

    hits.sort((a, b) {
      final x = int.tryParse(a.ip.split('.').last) ?? 0;
      final y = int.tryParse(b.ip.split('.').last) ?? 0;
      if (x != y) return x.compareTo(y);
      return a.port.compareTo(b.port);
    });

    final total = targets.length;
    final ms = sw.elapsedMilliseconds;
    final portText = ports.join('/');
    String summary;
    if (hits.isNotEmpty) {
      summary = '✓ 找到 ${hits.length} 个可用地址（端口 $portText）：'
          '${hits.map((e) => e.label).join('  ')}\n'
          '扫了 $total 个组合，用时 $ms ms';
    } else {
      final blocked = (errno[65] ?? 0) + (errno[51] ?? 0) + (errno[1] ?? 0);
      final refused = errno[61] ?? 0;
      if (blocked >= total * 0.8 && ms < 6000) {
        summary = '✗ $total 个组合全部被系统立即拒绝'
            '（errno 65×${errno[65] ?? 0} / 51×${errno[51] ?? 0} / 1×${errno[1] ?? 0}，'
            '用时 $ms ms）\n→ 基本可以断定是 iOS「本地网络」权限没落到本 App';
      } else if (refused > 0) {
        summary = '✗ 有 $refused 个地址在线但 $portText 端口没开'
            '（errno 61 拒绝，用时 $ms ms）\n→ 网络是通的，是 broker 没起来或端口不对';
      } else {
        summary = '✗ 没发现开放 $portText 的设备（$total 个组合，用时 $ms ms）'
            '\n→ broker 没启动 / 不在同一网段 / 被路由器隔离';
      }
    }
    return ScanResult(hits, summary, errno);
  }

  /// 连一次公网 broker（真实 MQTT 握手）。
  /// 成功 → App 的 MQTT 实现没问题，局域网连不上就是权限/网络的事；
  /// 失败 → 手机整体出网有问题（或该 broker 被墙）。
  static Future<ProbeResult> publicBrokerTest({
    String host = 'broker.emqx.io',
    int port = 1883,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final svc = MqttService();
    final cfg = MqttConfig(
      host: host,
      port: port,
      clientId:
          'mqtt_panel_diag_${DateTime.now().millisecondsSinceEpoch % 100000}',
    );
    final ok = await svc.connect(cfg, timeout: timeout, useWill: false);
    final err = svc.lastError;
    svc.disconnect();
    if (ok) {
      return const ProbeResult(
          true,
          '✓ 公网 broker 连接成功（broker.emqx.io:1883）\n'
          '说明 App 的 MQTT 协议栈、出网都正常 —— 局域网连不上就只剩'
          '「本地网络授权」或「地址/端口写错」两种可能');
    }
    return ProbeResult(
        false,
        '✗ 公网 broker 也连不上（$host:$port）：$err\n'
        '说明是手机出网/App 运行环境问题，不是本地网络授权');
  }
}
