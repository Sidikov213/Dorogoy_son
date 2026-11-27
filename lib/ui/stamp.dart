import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Круглая печать с текстом по окружности, медленно вращается.
class RotatingStamp extends StatefulWidget {
  const RotatingStamp({
    super.key,
    required this.text,
    this.size = 120,
    this.color = C.ember,
    this.center,
    this.spin = true,
  });

  final String text;
  final double size;
  final Color color;
  final Widget? center;
  final bool spin;

  @override
  State<RotatingStamp> createState() => _RotatingStampState();
}

class _RotatingStampState extends State<RotatingStamp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !widget.spin || (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _c,
            builder: (context, child) => Transform.rotate(angle: _c.value * 2 * math.pi, child: child),
            child: CustomPaint(size: Size.square(widget.size), painter: _CirclePainter(widget.text, widget.color)),
          ),
          ?widget.center,
        ],
      ),
    );
  }
}

class _CirclePainter extends CustomPainter {
  _CirclePainter(this.text, this.color);
  final String text;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    final ring = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(center, r - 1, ring);
    canvas.drawCircle(center, r * 0.62, ring);

    final fontSize = size.width * 0.095;
    final style = TextStyle(
      fontFamily: 'Manrope',
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: 0,
      color: color,
    );
    final radius = r * 0.81;
    final chars = text.characters.toList();
    // Ширина символов, чтобы расставить их по окружности равномерно.
    final painters = [
      for (final ch in chars)
        TextPainter(
          text: TextSpan(text: ch, style: style),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    final total = painters.fold<double>(0, (s, p) => s + p.width);
    final gap = (2 * math.pi * radius - total) / chars.length;
    var angle = -math.pi / 2;
    for (final p in painters) {
      final a = angle + (p.width / 2) / radius;
      canvas.save();
      canvas.translate(center.dx + radius * math.cos(a), center.dy + radius * math.sin(a));
      canvas.rotate(a + math.pi / 2);
      p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
      canvas.restore();
      angle += (p.width + gap) / radius;
    }
  }

  @override
  bool shouldRepaint(_CirclePainter old) => old.text != text || old.color != color;
}
