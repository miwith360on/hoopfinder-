import 'package:flutter/material.dart';

import '../theme.dart';

/// A court-shaped map pin (concept art version A). The selected court turns
/// orange. Indoor courts say GYM. Player-added courts get a small blue dot.
class CourtPin extends StatelessWidget {
  const CourtPin({
    super.key,
    required this.selected,
    required this.indoor,
    this.playerAdded = false,
  });

  static const width = 52.0;
  static const height = 36.0;

  final bool selected;
  final bool indoor;
  final bool playerAdded;

  @override
  Widget build(BuildContext context) {
    final fill = selected ? HF.orange : HF.ink;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.topCenter,
        children: [
          Positioned(
            bottom: 0,
            child: CustomPaint(
              size: const Size(10, 7),
              painter: _TailPainter(fill),
            ),
          ),
          Container(
            width: indoor ? 50 : 44,
            height: 29,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(7),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 4),
              ],
            ),
            alignment: Alignment.center,
            child: indoor
                ? const Text(
                    'GYM',
                    style: TextStyle(
                      color: Color(0xFF111111),
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  )
                : CustomPaint(
                    size: const Size(32, 18),
                    painter: _CourtLinesPainter(),
                  ),
          ),
          if (playerAdded)
            Positioned(
              top: -3,
              right: indoor ? -1 : 2,
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: HF.blue,
                  shape: BoxShape.circle,
                  border: Border.all(color: HF.bg, width: 1.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CourtLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF111111)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final r = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.deflate(0.75), const Radius.circular(2)),
      p,
    );
    canvas.drawLine(
      Offset(size.width / 2, 0.75),
      Offset(size.width / 2, size.height - 0.75),
      p,
    );
    canvas.drawCircle(r.center, 4, p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TailPainter extends CustomPainter {
  _TailPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) => old.color != color;
}
