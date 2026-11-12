// 纯 CustomPainter 自绘折线图，不依赖任何第三方图表库。
import 'package:flutter/material.dart';
import '../models.dart';

class ChartPainter extends CustomPainter {
  final List<DataPoint> points;
  final double minV;
  final double maxV;
  final Color color;
  final bool dark;

  ChartPainter({
    required this.points,
    required this.minV,
    required this.maxV,
    required this.color,
    required this.dark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridColor = dark
        ? Colors.white.withOpacity(0.08)
        : Colors.black.withOpacity(0.08);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const left = 38.0;
    const top = 10.0;
    final right = size.width - 8;
    final bottom = size.height - 20;
    final w = right - left;
    final h = bottom - top;
    if (w <= 0 || h <= 0) return;

    // 横向网格 + Y 轴刻度
    final labelStyle = TextStyle(
      color: dark ? Colors.white54 : Colors.black54,
      fontSize: 10,
    );
    for (int i = 0; i <= 4; i++) {
      final y = top + h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
      final val = maxV - (maxV - minV) * i / 4;
      final tp = TextPainter(
        text: TextSpan(text: _fmt(val), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - tp.height / 2));
    }

    if (points.isEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: '等待数据…',
          style: TextStyle(
              color: dark ? Colors.white38 : Colors.black38, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
      return;
    }

    double lo = minV;
    double hi = maxV;
    if (hi - lo < 0.0001) {
      hi = lo + 1;
    }

    Offset pt(int i) {
      final x = points.length == 1
          ? right
          : left + w * i / (points.length - 1);
      final v = points[i].v;
      final norm = ((v - lo) / (hi - lo)).clamp(0.0, 1.0);
      return Offset(x, bottom - h * norm);
    }

    final path = Path();
    for (int i = 0; i < points.length; i++) {
      final p = pt(i);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }

    // 渐变填充
    final fill = Path.from(path)
      ..lineTo(pt(points.length - 1).dx, bottom)
      ..lineTo(pt(0).dx, bottom)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withOpacity(0.35), color.withOpacity(0.02)],
        ).createShader(Rect.fromLTRB(left, top, right, bottom)),
    );

    // 折线
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    // 末点高亮
    final last = pt(points.length - 1);
    canvas.drawCircle(last, 4.0, Paint()..color = color);
    canvas.drawCircle(
        last,
        4.0,
        Paint()
          ..color = color.withOpacity(0.3)
          ..strokeWidth = 6
          ..style = PaintingStyle.stroke);
  }

  String _fmt(double v) {
    if (v.abs() >= 100) return v.toStringAsFixed(0);
    return v.toStringAsFixed(1);
  }

  @override
  bool shouldRepaint(covariant ChartPainter oldDelegate) =>
      oldDelegate.points.length != points.length ||
      oldDelegate.minV != minV ||
      oldDelegate.maxV != maxV ||
      oldDelegate.color != color ||
      oldDelegate.dark != dark ||
      (points.isNotEmpty &&
          oldDelegate.points.isNotEmpty &&
          oldDelegate.points.last.v != points.last.v);
}
