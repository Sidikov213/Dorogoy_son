import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// «Потяни, чтобы заплатить». Случайным касанием деньги не списать:
/// нужно дотянуть ручку до конца.
class SlideToPay extends StatefulWidget {
  const SlideToPay({
    super.key,
    required this.label,
    required this.price,
    required this.onConfirmed,
    this.filled = false,
    this.disabledText,
  });

  final String label;
  final String price;
  final Future<void> Function() onConfirmed;
  final bool filled;

  /// Если задано — слайдер выключен и показывает этот текст.
  final String? disabledText;

  @override
  State<SlideToPay> createState() => _SlideToPayState();
}

class _SlideToPayState extends State<SlideToPay> with SingleTickerProviderStateMixin {
  static const _h = 68.0;
  static const _knob = 56.0;
  double _drag = 0;
  bool _working = false;
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() => setState(() => _drag = _from * (1 - Curves.easeOutCubic.transform(_back.value))));
  double _from = 0;

  /// Сколько ручка может проехать: ширина дорожки минус ручка и отступы.
  /// Ширину читаем только в обработчиках жестов, когда разметка уже готова.
  double _lastMax = 300;
  double get _max {
    final w = context.size?.width ?? 0;
    if (w > 0) _lastMax = w - _knob - 12;
    return _lastMax;
  }

  bool get _enabled => widget.disabledText == null && !_working;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  Future<void> _release() async {
    final max = _max;
    if (_drag >= max * 0.88 && _enabled) {
      setState(() {
        _drag = max;
        _working = true;
      });
      HapticFeedback.heavyImpact();
      try {
        await widget.onConfirmed();
      } finally {
        if (mounted) {
          setState(() => _working = false);
          _from = _drag;
          _back.forward(from: 0);
        }
      }
    } else {
      _from = _drag;
      _back.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.filled ? C.ink : C.ember;
    return Builder(
      builder: (context) {
        final t = (_drag / _lastMax).clamp(0.0, 1.0);
        final disabled = widget.disabledText != null;
        return Semantics(
          button: true,
          enabled: _enabled,
          label: disabled ? widget.disabledText : '${widget.label}, ${widget.price}. Потяни вправо, чтобы заплатить',
          child: Opacity(
            opacity: disabled ? 0.5 : 1,
            child: Container(
              height: _h,
              decoration: BoxDecoration(
                color: widget.filled ? C.ember : Colors.transparent,
                borderRadius: BorderRadius.circular(_h / 2),
                border: Border.all(color: disabled ? C.inkSoft : C.ember, width: 1.6),
              ),
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  // Заливка за ручкой.
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: _drag + _knob + 6,
                    child: Container(
                      decoration: BoxDecoration(
                        color: (widget.filled ? C.emberDeep : C.ember).withValues(alpha: widget.filled ? 0.9 : 0.18),
                        borderRadius: BorderRadius.circular(_h / 2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: _knob + 20, right: 22),
                    child: Opacity(
                      opacity: 1 - t * 0.8,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              disabled ? widget.disabledText! : widget.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.ui(16, color: disabled ? C.inkSoft : fg, weight: FontWeight.w700, height: 1.1),
                            ),
                          ),
                          if (!disabled)
                            Text(
                              widget.price,
                              style: T.mono(16, color: fg, weight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 6 + _drag,
                    child: GestureDetector(
                      onHorizontalDragUpdate: _enabled
                          ? (d) => setState(() {
                              _back.stop();
                              _drag = (_drag + d.delta.dx).clamp(0, _max);
                            })
                          : null,
                      onHorizontalDragEnd: _enabled ? (_) => _release() : null,
                      child: Container(
                        width: _knob,
                        height: _knob,
                        decoration: BoxDecoration(color: widget.filled ? C.ink : C.ember, shape: BoxShape.circle),
                        alignment: Alignment.center,
                        child: _working
                            ? SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: widget.filled ? C.ember : C.paper,
                                ),
                              )
                            : Text(
                                '→',
                                style: T.ui(
                                  24,
                                  color: widget.filled ? C.ember : C.paper,
                                  weight: FontWeight.w800,
                                  height: 1,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
