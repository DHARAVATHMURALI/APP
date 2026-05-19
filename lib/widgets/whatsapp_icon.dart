import 'dart:math';
import 'package:flutter/material.dart';

class WhatsAppIcon extends StatelessWidget {
  final double size;
  const WhatsAppIcon({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _WhatsAppPainter()),
    );
  }
}

class _WhatsAppPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s / 2, s / 2);
    final radius = s / 2;

    // Green circle background
    final bgPaint = Paint()..color = const Color(0xFF25D366);
    canvas.drawCircle(center, radius, bgPaint);

    // Phone handset icon (simplified)
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.06
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Draw speech bubble outline
    final bubbleRadius = s * 0.34;
    final bubbleCenter = Offset(s * 0.48, s * 0.45);
    canvas.drawCircle(bubbleCenter, bubbleRadius, paint);

    // Draw the tail of the speech bubble
    final tailPath = Path();
    tailPath.moveTo(s * 0.22, s * 0.62);
    tailPath.lineTo(s * 0.16, s * 0.78);
    tailPath.lineTo(s * 0.36, s * 0.66);
    canvas.drawPath(tailPath, fillPaint);

    // Clean up inner area of tail connection
    final innerClean = Paint()
      ..color = const Color(0xFF25D366)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(bubbleCenter, bubbleRadius - s * 0.06, innerClean);

    // Draw phone handset inside bubble
    final phonePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Simplified phone receiver as two arcs connected
    final phoneSize = s * 0.22;
    final phoneCenter = Offset(s * 0.48, s * 0.44);

    // Left earpiece
    final leftArc = Rect.fromCenter(
      center: Offset(phoneCenter.dx - phoneSize * 0.35, phoneCenter.dy - phoneSize * 0.15),
      width: phoneSize * 0.35,
      height: phoneSize * 0.5,
    );
    canvas.drawOval(leftArc, phonePaint);

    // Right earpiece
    final rightArc = Rect.fromCenter(
      center: Offset(phoneCenter.dx + phoneSize * 0.35, phoneCenter.dy + phoneSize * 0.15),
      width: phoneSize * 0.35,
      height: phoneSize * 0.5,
    );
    canvas.drawOval(rightArc, phonePaint);

    // Connecting bar (rotated)
    canvas.save();
    canvas.translate(phoneCenter.dx, phoneCenter.dy);
    canvas.rotate(-pi / 4.5);
    final barRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: phoneSize * 0.9, height: phoneSize * 0.2),
      Radius.circular(phoneSize * 0.1),
    );
    canvas.drawRRect(barRect, phonePaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
