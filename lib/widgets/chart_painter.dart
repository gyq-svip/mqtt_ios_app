// 多序列折线图（纯 CustomPainter 自绘，无第三方图表库）
// 每条线都可以有自己的一根 Y 轴，全部排在左侧、颜色与曲线一致；
// 底部还有起点/中点/终点时间。最多同时画 4 根 Y 轴（再多就看图例颜色）。
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../models.dart';

class ChartLine {
  final String label;
  final List<DataPoint> points;
  final Color color;
  final double minV;
  final double maxV;
  final String unit;
  final int decimals;

  const ChartLine(
    this.label,
    this.points,
    this.color,
    this.minV,
    this.maxV, {
    this.unit = '',
    this.decimals = 1,
  });
}

/// 轴上的数字：去掉多余 0，太大就取整数
String fmtAxisNum(double v, int decimals) {
  final a = v.abs();
  if (a >= 1000) return v.toStringAsFixed(0);
  if (a >= 100) return v.toStringAsFixed(decimals > 0 ? 1 : 0);
  final s = v.toStringAsFixed(decimals.clamp(0, 2));
  if (!s.contains('.')) return s;
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

String _hhmm(int ts) {
  final d = DateTime.fromMillisecondsSinceEpoch(ts);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.hour)}:${p(d.minute)}';
}

class ChartPainter extends CustomPainter {
  final List<ChartLine> lines;
  final bool dark;
  final bool showAxis; // 是否画刻度数值
  final int startTs;
  final int endTs;

  const ChartPainter({
    required this.lines,
    required this.dark,
    this.showAxis = true,
    this.startTs = 0,
    this.endTs = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridColor =
        dark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.08);
    final labelColor = dark ? Colors.white : Colors.black;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // ---- 左侧刻度列：每条线一列，颜色跟着线走 ----
    var axisCount = showAxis ? math.min(lines.length, 4) : 0;
    var perCol = 30.0;
    if (size.width < 260) perCol = 26;
    // 列太宽会把绘图区挤没，动态收窄
    while (axisCount > 1 && size.width - 8 - perCol * axisCount < 80) {
      perCol -= 2;
      if (perCol <= 20) {
        axisCount = 1;
        break;
      }
    }
    final leftPad = showAxis ? 4 + perCol * axisCount : 6.0;
    final rightPad = showAxis ? 10.0 : 6.0;
    const top = 12.0;
    final bottom = size.height - (showAxis ? 16.0 : 6.0);
    final l = leftPad;
    final r = size.width - rightPad;
    final w = r - l;
    final h = bottom - top;

    // ---- Y 轴刻度：每列 3 个值（上/中/下），颜色 = 对应曲线颜色 ----
    if (showAxis && w > 20 && h > 10) {
      for (int j = 0; j < axisCount && j < lines.length; j++) {
        final ln = lines[j];
        final colRight = 4 + perCol * (j + 1) - 3;
        var lo = ln.minV;
        var hi = ln.maxV;
        if (hi - lo < 0.0001) hi = lo + 1;
        for (int i = 0; i <= 2; i++) {
          final y = top + h * i / 2;
          final v = hi - (hi - lo) * i / 2;
          _drawText(
            canvas,
            fmtAxisNum(v, ln.decimals),
            Offset(colRight, y),
            8,
            ln.color.withOpacity(0.9),
            alignRight: true,
            alignCenterY: true,
          );
          // 小色条，进一步表明这个刻度属于哪条线
          canvas.drawRect(
            Rect.fromLTWH(colRight + 3, y - 0.6, 4, 1.2),
            Paint()..color = ln.color.withOpacity(0.8),
          );
        }
        if (ln.unit.isNotEmpty && h > 60) {
          _drawText(canvas, ln.unit, Offset(colRight, top - 10), 7,
              ln.color.withOpacity(0.65),
              alignRight: true);
        }
      }
    }

    if (w <= 4 || h <= 4) return;

    // ---- 网格 ----
    for (int i = 0; i <= 4; i++) {
      final y = top + h * i / 4;
      canvas.drawLine(Offset(l, y), Offset(r, y), gridPaint);
    }
    for (int i = 0; i <= 4; i++) {
      final x = l + w * i / 4;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), gridPaint);
    }

    final hasData = lines.any((e) => e.points.isNotEmpty);
    if (!hasData) {
      final tp = TextPainter(
        text: TextSpan(
          text: '等待数据…',
          style: TextStyle(
              color: dark ? Colors.white38 : Colors.black38, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas,
          Offset(l + (w - tp.width) / 2, (size.height - tp.height) / 2));
      return;
    }

    final maxLen =
        lines.map((e) => e.points.length).fold<int>(0, (a, b) => b > a ? b : a);
    if (maxLen <= 0) return;
    final denom = (maxLen - 1) < 1 ? 1 : (maxLen - 1);

    for (final line in lines) {
      if (line.points.isEmpty) continue;
      var lo = line.minV;
      var hi = line.maxV;
      if (hi - lo < 0.0001) hi = lo + 1;

      final len = line.points.length;
      final shift = maxLen - len;
      final path = Path();
      Offset first = Offset.zero;
      for (int i = 0; i < len; i++) {
        final x = maxLen == 1 ? r : l + w * (i + shift) / denom;
        final norm = ((line.points[i].v - lo) / (hi - lo)).clamp(0.0, 1.0);
        final q = Offset(x, bottom - h * norm);
        if (i == 0) {
          first = q;
          path.moveTo(q.dx, q.dy);
        } else {
          path.lineTo(q.dx, q.dy);
        }
      }

      if (len > 1) {
        final fill = Path.from(path)
          ..lineTo(r, bottom)
          ..lineTo(first.dx, bottom)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..color = line.color.withOpacity(0.10)
            ..style = PaintingStyle.fill,
        );
      }

      canvas.drawPath(
        path,
        Paint()
          ..color = line.color
          ..strokeWidth = 2.0
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );

      final norm = ((line.points.last.v - lo) / (hi - lo)).clamp(0.0, 1.0);
      final tip = Offset(r, bottom - h * norm);
      canvas.drawCircle(tip, 3.6, Paint()..color = line.color);
      canvas.drawCircle(
          tip,
          6.5,
          Paint()
            ..color = line.color.withOpacity(0.25)
            ..style = PaintingStyle.fill);
    }

    // ---- 底部时间刻度 ----
    if (showAxis && startTs > 0 && endTs > startTs && w > 150) {
      _drawText(canvas, _hhmm(startTs), Offset(l, bottom + 4), 8,
          labelColor.withOpacity(0.45));
      if (w > 240) {
        _drawText(canvas, _hhmm((startTs + endTs) ~/ 2),
            Offset(l + w / 2, bottom + 4), 8, labelColor.withOpacity(0.45),
            alignCenterX: true);
      }
      _drawText(canvas, _hhmm(endTs), Offset(r, bottom + 4), 8,
          labelColor.withOpacity(0.45), alignRight: true);
    }
  }

  void _drawText(Canvas canvas, String s, Offset at, double size, Color color,
      {bool alignRight = false,
      bool alignCenterX = false,
      bool alignCenterY = false}) {
    if (s.isEmpty) return;
    final tp = TextPainter(
      text: TextSpan(
          text: s, style: TextStyle(fontSize: size, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    var dx = at.dx;
    if (alignRight) dx -= tp.width;
    if (alignCenterX) dx -= tp.width / 2;
    var dy = at.dy;
    if (alignCenterY) dy -= tp.height / 2;
    tp.paint(canvas, Offset(dx, dy));
  }

  @override
  bool shouldRepaint(covariant ChartPainter oldDelegate) {
    if (oldDelegate.lines.length != lines.length ||
        oldDelegate.dark != dark ||
        oldDelegate.showAxis != showAxis ||
        oldDelegate.startTs != startTs ||
        oldDelegate.endTs != endTs) {
      return true;
    }
    for (int i = 0; i < lines.length; i++) {
      final a = oldDelegate.lines[i];
      final b = lines[i];
      if (a.points.length != b.points.length ||
          a.color != b.color ||
          a.minV != b.minV ||
          a.maxV != b.maxV) {
        return true;
      }
      if (b.points.isNotEmpty &&
          a.points.isNotEmpty &&
          a.points.last.v != b.points.last.v) {
        return true;
      }
    }
    return false;
  }
}
