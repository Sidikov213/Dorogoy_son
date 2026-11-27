import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../kit.dart';
import '../theme.dart';
import 'qr_view.dart';

/// Квадратное окно камеры с уголками-видоискателем. Принимает только код, для которого
/// [isValid] вернул true; на чужой код на 2 секунды показывает [wrongText].
class QrScanBox extends StatefulWidget {
  const QrScanBox({super.key, required this.isValid, required this.onValid, this.wrongText = 'Это не твой код'});

  final bool Function(String raw) isValid;
  final VoidCallback onValid;
  final String wrongText;

  @override
  State<QrScanBox> createState() => _QrScanBoxState();
}

class _QrScanBoxState extends State<QrScanBox> {
  bool _done = false;
  bool _wrong = false;
  Timer? _wrongTimer;

  @override
  void dispose() {
    _wrongTimer?.cancel();
    super.dispose();
  }

  void _onCode(String raw) {
    if (_done) return;
    if (widget.isValid(raw)) {
      _done = true;
      HapticFeedback.mediumImpact();
      widget.onValid();
    } else if (!_wrong) {
      HapticFeedback.vibrate();
      setState(() => _wrong = true);
      _wrongTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _wrong = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: QrView(onCode: _onCode),
          ),
          IgnorePointer(child: CustomPaint(painter: _CornersPainter(_wrong ? C.ember : C.brass))),
          if (_wrong)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(padding: const EdgeInsets.only(bottom: 18), child: Tag(widget.wrongText, filled: true)),
            ),
        ],
      ),
    );
  }
}

class _CornersPainter extends CustomPainter {
  _CornersPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 34.0, inset = 18.0;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [
      (inset, inset, 1.0, 1.0),
      (w - inset, inset, -1.0, 1.0),
      (inset, h - inset, 1.0, -1.0),
      (w - inset, h - inset, -1.0, -1.0),
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, y + l * dy)
          ..lineTo(x, y + 8 * dy)
          ..quadraticBezierTo(x, y, x + 8 * dx, y)
          ..lineTo(x + l * dx, y),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_CornersPainter old) => old.color != color;
}
