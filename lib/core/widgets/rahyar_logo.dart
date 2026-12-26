// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

/// Custom painted Rahyar brand emblem (open book, rising path, and guiding star).
class RahyarLogo extends StatelessWidget {
  const RahyarLogo({this.size = 38, this.showBadge = false, super.key});

  final double size;
  final bool showBadge;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final glyph = CustomPaint(
      size: Size.square(showBadge ? size * 0.72 : size),
      painter: _RahyarLogoPainter(primary: primary, dark: dark),
    );
    if (!showBadge) return glyph;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: primary.withValues(alpha: dark ? 0.14 : 0.12),
        borderRadius: BorderRadius.circular(size * 0.32),
        border: Border.all(color: primary.withValues(alpha: 0.25)),
      ),
      child: glyph,
    );
  }
}

class _RahyarLogoPainter extends CustomPainter {
  const _RahyarLogoPainter({required this.primary, required this.dark});

  final Color primary;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);

    final secondary = Color.lerp(primary, Colors.white, dark ? 0.35 : 0.15)!;
    final arcPaint = Paint()
      ..color = primary.withValues(alpha: 0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      const Rect.fromLTWH(20, 22, 60, 60),
      3.3,
      2.83,
      false,
      arcPaint,
    );

    final leftWing = Path()
      ..moveTo(14, 72)
      ..quadraticBezierTo(26, 53, 47, 56)
      ..lineTo(47, 82)
      ..quadraticBezierTo(27, 79, 14, 88)
      ..close();
    canvas.drawPath(leftWing, Paint()..color = primary);

    final rightWing = Path()
      ..moveTo(86, 72)
      ..quadraticBezierTo(74, 53, 53, 56)
      ..lineTo(53, 82)
      ..quadraticBezierTo(73, 79, 86, 88)
      ..close();
    canvas.drawPath(rightWing, Paint()..color = secondary);

    final pathPaint = Paint()
      ..color = dark ? const Color(0xFFA7F3D0) : primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final chevron = Path()
      ..moveTo(28, 51)
      ..lineTo(50, 31)
      ..lineTo(72, 51);
    canvas.drawPath(chevron, pathPaint);

    final star = Path()
      ..moveTo(50, 10)
      ..lineTo(53.8, 20.2)
      ..lineTo(64, 24)
      ..lineTo(53.8, 27.8)
      ..lineTo(50, 38)
      ..lineTo(46.2, 27.8)
      ..lineTo(36, 24)
      ..lineTo(46.2, 20.2)
      ..close();
    canvas.drawPath(star, Paint()..color = const Color(0xFFF5B942));

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RahyarLogoPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.dark != dark;
}
