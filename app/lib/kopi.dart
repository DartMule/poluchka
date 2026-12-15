import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';

/// Копи бережёт маленькие накопления и радуется спокойному прогрессу.
class KopiPortrait extends StatelessWidget {
  final bool celebrating;

  @Preview(name: 'Копи · рядом', size: Size(180, 180))
  const KopiPortrait({super.key, this.celebrating = false});

  @Preview(name: 'Копи · прогресс', size: Size(180, 180))
  const KopiPortrait.celebrating({super.key}) : celebrating = true;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(160, 160),
    painter: _KopiPainter(celebrating: celebrating),
  );
}

class _KopiPainter extends CustomPainter {
  final bool celebrating;
  const _KopiPainter({required this.celebrating});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    final scale = size.shortestSide / 160;
    canvas.translate(
      (size.width - 160 * scale) / 2,
      (size.height - 160 * scale) / 2,
    );
    canvas.scale(scale);
    final fill = Paint();
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2.6
      ..color = const Color(0xFF493B49);
    const fur = Color(0xFFB39CBA);
    const cream = Color(0xFFFFF3E5);

    // Мягкая опора и пушистый хвост за спиной.
    canvas.drawOval(
      const Rect.fromLTWH(26, 140, 112, 10),
      fill..color = const Color(0x167560D5),
    );
    canvas.drawPath(
      Path()
        ..moveTo(105, 133)
        ..cubicTo(153, 145, 160, 104, 139, 88)
        ..cubicTo(120, 74, 109, 89, 118, 101)
        ..cubicTo(133, 96, 139, 120, 112, 116)
        ..close(),
      fill..color = const Color(0xFF9682A5),
    );
    canvas.drawPath(
      Path()
        ..moveTo(121, 129)
        ..cubicTo(142, 129, 150, 109, 135, 97),
      line
        ..color = const Color(0xFFCBBAD5)
        ..strokeWidth = 3,
    );
    canvas.drawOval(const Rect.fromLTWH(43, 77, 77, 69), fill..color = fur);
    canvas.drawOval(const Rect.fromLTWH(56, 94, 48, 48), fill..color = cream);
    canvas.drawOval(
      const Rect.fromLTWH(42, 134, 30, 12),
      fill..color = const Color(0xFF9682A5),
    );
    canvas.drawOval(const Rect.fromLTWH(89, 134, 30, 12), fill);

    // Круглые уши и светлая маска сохраняют узнаваемый образ сони.
    canvas.drawCircle(const Offset(43, 39), 22, fill..color = fur);
    canvas.drawCircle(const Offset(112, 39), 22, fill);
    canvas.drawCircle(
      const Offset(43, 39),
      13,
      fill..color = const Color(0xFFE8CBD5),
    );
    canvas.drawCircle(const Offset(112, 39), 13, fill);
    canvas.drawPath(
      Path()
        ..moveTo(31, 64)
        ..cubicTo(30, 30, 56, 21, 78, 28)
        ..cubicTo(106, 20, 130, 40, 126, 69)
        ..cubicTo(123, 98, 103, 108, 78, 107)
        ..cubicTo(49, 108, 30, 92, 31, 64)
        ..close(),
      fill..color = fur,
    );
    canvas.drawPath(
      Path()
        ..moveTo(40, 69)
        ..cubicTo(43, 48, 64, 45, 78, 63)
        ..cubicTo(94, 45, 116, 48, 118, 69)
        ..cubicTo(124, 94, 100, 104, 78, 103)
        ..cubicTo(54, 105, 35, 90, 40, 69)
        ..close(),
      fill..color = cream,
    );
    canvas.drawOval(
      const Rect.fromLTWH(40, 78, 17, 9),
      fill..color = const Color(0xFFF0BCC3),
    );
    canvas.drawOval(const Rect.fromLTWH(101, 78, 17, 9), fill);
    line
      ..color = const Color(0xFF493B49)
      ..strokeWidth = 2.6;
    if (celebrating) {
      canvas.drawPath(
        Path()
          ..moveTo(53, 71)
          ..quadraticBezierTo(60, 61, 67, 71),
        line,
      );
      canvas.drawPath(
        Path()
          ..moveTo(90, 71)
          ..quadraticBezierTo(97, 61, 104, 71),
        line,
      );
    } else {
      canvas.drawOval(
        const Rect.fromLTWH(57, 64, 7, 10),
        fill..color = line.color,
      );
      canvas.drawOval(const Rect.fromLTWH(93, 64, 7, 10), fill);
      canvas.drawCircle(const Offset(59, 66), 1.4, fill..color = Colors.white);
      canvas.drawCircle(const Offset(95, 66), 1.4, fill);
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(73, 77, 11, 7),
        const Radius.circular(4),
      ),
      fill..color = line.color,
    );
    canvas.drawPath(
      Path()
        ..moveTo(78.5, 84)
        ..lineTo(78.5, 87)
        ..moveTo(71, 87)
        ..quadraticBezierTo(78.5, 95, 86, 87),
      line,
    );
    line
      ..color = const Color(0xFFBBA4B9)
      ..strokeWidth = 1.5;
    canvas.drawLine(const Offset(48, 85), const Offset(32, 82), line);
    canvas.drawLine(const Offset(109, 85), const Offset(125, 82), line);

    // Одна монетка: накопления начинаются с малого.
    canvas.drawCircle(
      const Offset(81, 121),
      18,
      fill..color = const Color(0xFFEABB70),
    );
    canvas.drawCircle(
      const Offset(81, 121),
      13,
      line
        ..color = const Color(0xFFC58D46)
        ..strokeWidth = 1.5,
    );
    canvas.drawPath(
      Path()
        ..moveTo(81, 113)
        ..lineTo(81, 129)
        ..moveTo(77, 116)
        ..lineTo(82, 116)
        ..quadraticBezierTo(89, 120, 82, 123)
        ..lineTo(77, 123)
        ..moveTo(77, 126)
        ..lineTo(84, 126),
      line..strokeWidth = 2,
    );
    canvas.drawOval(const Rect.fromLTWH(48, 108, 22, 14), fill..color = fur);
    canvas.drawOval(const Rect.fromLTWH(94, 108, 22, 14), fill);
    if (celebrating) {
      canvas.drawPath(
        Path()
          ..moveTo(139, 44)
          ..lineTo(139, 54)
          ..moveTo(134, 49)
          ..lineTo(144, 49)
          ..moveTo(22, 100)
          ..lineTo(22, 106)
          ..moveTo(19, 103)
          ..lineTo(25, 103),
        line
          ..color = const Color(0xFF8870CA)
          ..strokeWidth = 2.4,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KopiPainter oldDelegate) =>
      celebrating != oldDelegate.celebrating;
}
