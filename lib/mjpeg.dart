// MJPEG 拉流：ESP32-CAM / 大部分 IP 摄像头都提供 multipart/x-mixed-replace 的 JPEG 流。
// 不用任何第三方包：直接 http 读字节流，按 JPEG 的 SOI(FFD8)/EOI(FFD9) 切帧。
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// 从 URL 拉 MJPEG 帧；每收到一帧 yield 一张 JPEG。
/// - 支持 http/https（自签证书也放行，局域网摄像头常自签）
/// - 连接断开/超时会抛异常，由界面负责重连
Stream<Uint8List> mjpegFrames(String url,
    {Duration timeout = const Duration(seconds: 8)}) async* {
  final uri = Uri.parse(url);
  final client = HttpClient()
    ..connectionTimeout = timeout
    ..idleTimeout = const Duration(seconds: 20)
    ..badCertificateCallback = (cert, host, port) => true;
  try {
    final req = await client.getUrl(uri).timeout(timeout);
    req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    final res = await req.close().timeout(timeout);
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}', uri: uri);
    }
    final buf = <int>[];
    await for (final chunk in res) {
      buf.addAll(chunk);
      // 一帧一帧往外切；找不到完整帧就继续攒
      while (true) {
        final start = _indexOf(buf, 0xFF, 0xD8, 0);
        if (start < 0) {
          // 全是垃圾数据（比如 multipart 头），只保留最后 1 字节防止 SOI 被截断
          if (buf.length > 4096) buf.removeRange(0, buf.length - 1);
          break;
        }
        if (start > 0) buf.removeRange(0, start);
        final end = _indexOf(buf, 0xFF, 0xD9, 2);
        if (end < 0) {
          // 帧还没收完；超过 3MB 还没结束说明格式不对，丢掉重来
          if (buf.length > 3 * 1024 * 1024) buf.clear();
          break;
        }
        final frame = Uint8List.fromList(buf.sublist(0, end + 2));
        buf.removeRange(0, end + 2);
        yield frame;
      }
    }
  } finally {
    client.close(force: true);
  }
}

int _indexOf(List<int> b, int a, int c, int from) {
  for (int i = from; i + 1 < b.length; i++) {
    if (b[i] == a && b[i + 1] == c) return i;
  }
  return -1;
}
