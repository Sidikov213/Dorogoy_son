import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'kit.dart';
import 'theme.dart';

/// Бумажный чек с «оторванными» зубчатыми краями.
class Receipt extends StatelessWidget {
  const Receipt({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(22, 26, 22, 26),
    this.color = C.paper,
  });
  final List<Widget> children;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: const _ZigZag(),
      child: Container(
        color: color,
        child: Stack(
          children: [
            const Positioned.fill(child: Grain(opacity: 0.05, dark: true)),
            Padding(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZigZag extends CustomClipper<Path> {
  const _ZigZag();
  static const tooth = 10.0;
  static const depth = 6.0;

  @override
  Path getClip(Size size) {
    final p = Path()..moveTo(0, depth);
    final n = math.max(1, (size.width / tooth).floor());
    final w = size.width / n;
    for (var i = 0; i < n; i++) {
      p.lineTo(i * w + w / 2, 0);
      p.lineTo((i + 1) * w, depth);
    }
    p.lineTo(size.width, size.height - depth);
    for (var i = n; i > 0; i--) {
      p.lineTo(i * w - w / 2, size.height);
      p.lineTo((i - 1) * w, size.height - depth);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(_ZigZag oldClipper) => false;
}

/// Строка чека: «Ещё 10 минут ........ 30 ₽».
class ReceiptLine extends StatelessWidget {
  const ReceiptLine(this.label, this.value, {super.key, this.bold = false, this.color = C.ink, this.size = 13});
  final String label;
  final String value;
  final bool bold;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = T.mono(size, color: color, weight: bold ? FontWeight.w600 : FontWeight.w400);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
            child: Text(label, style: style, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 6),
          Expanded(child: Leader(color: color)),
          const SizedBox(width: 6),
          Text(value, style: style),
        ],
      ),
    );
  }
}

/// Пунктирный разделитель в чеке.
class ReceiptRule extends StatelessWidget {
  const ReceiptRule({super.key, this.color = C.inkSoft});
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: CustomPaint(painter: _DashPainter(color), size: const Size(double.infinity, 1)),
  );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 3.5, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

/// Штрихкод в подвале чека (декоративный, из номера).
class Barcode extends StatelessWidget {
  const Barcode({super.key, required this.seed, this.height = 38});
  final int seed;
  final double height;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _BarcodePainter(seed), size: Size(double.infinity, height));
}

class _BarcodePainter extends CustomPainter {
  _BarcodePainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed * 7919 + 13);
    final p = Paint()..color = C.ink;
    var x = 0.0;
    while (x < size.width) {
      final w = [1.0, 1.0, 2.0, 3.0][r.nextInt(4)];
      if (r.nextBool()) canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), p);
      x += w + [1.0, 2.0][r.nextInt(2)];
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) => old.seed != seed;
}
