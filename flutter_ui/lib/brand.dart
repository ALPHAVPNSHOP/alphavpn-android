import 'package:flutter/material.dart';

/// AlphaVPN's shared mark: a shield and an abstract A/tunnel monogram.
/// Kept in Flutter so the same crisp artwork is used on every screen size.
class AlphaBrandMark extends StatelessWidget {
  const AlphaBrandMark({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * .27),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF34485D), Color(0xFF172331), Color(0xFF0D151F)],
      ),
      border: Border.all(color: const Color(0xFF7890A8).withOpacity(.48), width: 1),
      boxShadow: [
        BoxShadow(color: const Color(0xFF07111D).withOpacity(.34), blurRadius: size * .25, offset: Offset(0, size * .10)),
        BoxShadow(color: const Color(0xFF9FB5CA).withOpacity(.08), blurRadius: size * .12, spreadRadius: 1),
      ],
    ),
    child: CustomPaint(painter: _AlphaBrandPainter()),
  );
}

class _AlphaBrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale);
    final shield = Path()
      ..moveTo(50, 9)
      ..lineTo(84, 22)
      ..lineTo(82, 54)
      ..cubicTo(81, 72, 68, 86, 50, 93)
      ..cubicTo(32, 86, 19, 72, 18, 54)
      ..lineTo(16, 22)
      ..close();
    canvas.drawPath(shield, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFDCE7F0), Color(0xFF8EA7BF), Color(0xFF526C86)],
      ).createShader(const Rect.fromLTWH(12, 8, 78, 88)));
    final inset = Path()
      ..moveTo(50, 17)
      ..lineTo(76, 27)
      ..lineTo(74, 53)
      ..cubicTo(73, 68, 63, 79, 50, 85)
      ..cubicTo(37, 79, 27, 68, 26, 53)
      ..lineTo(24, 27)
      ..close();
    canvas.drawPath(inset, Paint()..color = const Color(0xFF142231));
    final a = Path()
      ..moveTo(50, 28)
      ..lineTo(28, 69)
      ..lineTo(39, 69)
      ..lineTo(50, 47)
      ..lineTo(61, 69)
      ..lineTo(72, 69)
      ..close();
    canvas.drawPath(a, Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF4F7FA), Color(0xFF9CB2C8)],
      ).createShader(const Rect.fromLTWH(26, 27, 48, 44)));
    final cut = Path()
      ..moveTo(44, 58)
      ..lineTo(56, 58)
      ..lineTo(60, 66)
      ..lineTo(40, 66)
      ..close();
    canvas.drawPath(cut, Paint()..color = const Color(0xFF142231));
    final tunnel = Paint()
      ..color = const Color(0xFF7892AC).withOpacity(.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawArc(const Rect.fromLTWH(32, 66, 36, 20), 3.35, 2.47, false, tunnel);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
