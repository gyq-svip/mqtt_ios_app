// 多序列折线图（纯 CustomPainter 自绘，无第三方图表库）
import 'package:flutter/material.dart';
import '../models.dart';

class ChartLine {
  final String label;
  final List<DataPoint> points;
  final Color color;
  final double minV;
  final double maxV;
  const ChartLine(this.label, this.points, this.color, this.minV, this.maxV);
}

class ChartPainter extends CustomPainter {
  final List<ChartLine> lines;
  final bool dark;

  const ChartPainter({required this.lines, required this.dark});

  @override
  void paint(Canvas canvas, Size size) {
    final gridColor = dark
        ? Colors.white.withOpacity(0.08)
        : Colors.black.withOpacity(0.08);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const left = 6.0;
    const top = 8.0;
    final right = size.width - 6;
    final bottom = size.height - 6;
    final w = right - left;
    final h = bottom - top;
    if (w <= 0 || h <= 0) return;

    for (int i = 0; i <= 4; i++) {
      final y = top + h * i / 4;
      canvas.drawLine(Offset(left, y), Offset(right, y), gridPaint);
    }
    for (int i = 0; i <= 4; i++) {
      final x = left + w * i / 4;
      canvas.drawLine(Offset(x, top), Offset(x, bottom), gridPaint);
    }

    final hasData = lines.any((l) => l.points.isNotEmpty);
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
          Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2));
      return;
    }

    final maxLen = lines
        .map((l) => l.points.length)
        .fold<int>(0, (a, b) => b > a ? b : a);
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
        final x = maxLen == 1 ? right : left + w * (i + shift) / denom;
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
          ..lineTo(right, bottom)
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
      canvas.drawCircle(
          Offset(right, bottom - h * norm), 3.2, Paint()..color = line.color);
    }
  }

  @override
  bool shouldRepaint(covariant ChartPainter oldDelegate) {
    if (oldDelegate.lines.length != lines.length || oldDelegate.dark != dark) {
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
