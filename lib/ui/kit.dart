import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Зерно поверх тёмного фона, чтобы ночь не была плоской.
class Grain extends StatelessWidget {
  const Grain({super.key, this.opacity = 0.05, this.dark = false});
  final double opacity;
  final bool dark;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _GrainPainter(opacity, dark), size: Size.infinite),
    ),
  );
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.opacity, this.dark);
  final double opacity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final light = Paint()..color = (dark ? C.ink : Colors.white).withValues(alpha: opacity);
    final deep = Paint()..color = Colors.black.withValues(alpha: opacity * 1.4);
    final n = (size.width * size.height / 90).clamp(0, 22000).toInt();
    for (var i = 0; i < n; i++) {
      final x = r.nextDouble() * size.width;
      final y = r.nextDouble() * size.height;
      final s = r.nextDouble() < 0.85 ? 1.0 : 1.6;
      canvas.drawRect(Rect.fromLTWH(x, y, s, s), i.isEven ? light : deep);
    }
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.opacity != opacity || old.dark != dark;
}

/// Ночной фон: глубокий цвет, латунное «лунное» свечение и зерно.
class NightBackdrop extends StatelessWidget {
  const NightBackdrop({
    super.key,
    required this.child,
    this.glow = const Alignment(0.6, -0.75),
    this.glowColor = C.brassDeep,
  });
  final Widget child;
  final Alignment glow;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(color: C.night),
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: glow,
                  radius: 0.95,
                  colors: [glowColor.withValues(alpha: 0.22), glowColor.withValues(alpha: 0.05), Colors.transparent],
                  stops: const [0, 0.45, 1],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: Grain()),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

/// Мелкая разрядка над разделами: «СЛЕДУЮЩИЙ ПОДЪЁМ».
class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key, this.color = C.mist, this.dot});
  final String text;
  final Color color;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot != null) ...[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(text.toUpperCase(), style: T.kicker(color: color)),
        ),
      ],
    );
  }
}

/// Нажатие с лёгким «вдавливанием» вместо ряби.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.97, this.haptic = true});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool haptic;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: widget.onTap == null ? 0.45 : 1,
          duration: const Duration(milliseconds: 160),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Главная кнопка: плотная, крупная, со скруглением-«таблеткой».
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    this.onTap,
    this.background = C.paper,
    this.foreground = C.ink,
    this.trailing,
    this.height = 64,
    this.border,
  });
  final String label;
  final VoidCallback? onTap;
  final Color background;
  final Color foreground;
  final String? trailing;
  final double height;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 26),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(height / 2),
          border: border == null ? null : Border.all(color: border!, width: 1.4),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: T.ui(17, color: foreground, weight: FontWeight.w700, height: 1.1),
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: T.mono(15, color: foreground, weight: FontWeight.w600),
              ),
          ],
        ),
      ),
    );
  }
}

/// Небольшая кнопка-текст в рамке.
class GhostButton extends StatelessWidget {
  const GhostButton({super.key, required this.label, this.onTap, this.color = C.moon, this.icon});
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 6)],
            Text(
              label,
              style: T.ui(13, color: color, weight: FontWeight.w700, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}

/// Переключатель-таблетка.
class PillSwitch extends StatelessWidget {
  const PillSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      button: true,
      child: Pressable(
        scale: 0.94,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          width: 56,
          height: 32,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: value ? C.brass : C.nightHigh,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: value ? C.brass : C.nightLine),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: value ? C.ink : C.mist, shape: BoxShape.circle),
            ),
          ),
        ),
      ),
    );
  }
}

/// Плашка с тарифом/статусом.
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color = C.ember, this.filled = false});
  final String text;
  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: filled ? 1 : 0.45)),
      ),
      child: Text(
        text,
        style: T.mono(12, color: filled ? C.ink : color, weight: FontWeight.w600),
      ),
    );
  }
}

/// Время крупным курсивом: часы и минуты, двоеточие латунью.
class BigTime extends StatelessWidget {
  const BigTime({
    super.key,
    required this.hour,
    required this.minute,
    this.size = 120,
    this.color = C.moon,
    this.colonColor = C.brass,
  });
  final int hour;
  final int minute;
  final double size;
  final Color color;
  final Color colonColor;

  @override
  Widget build(BuildContext context) {
    final style = T.display(size, color: color);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: hour.toString().padLeft(2, '0')),
          TextSpan(
            text: ':',
            style: style.copyWith(color: colonColor),
          ),
          TextSpan(text: minute.toString().padLeft(2, '0')),
        ],
      ),
      style: style,
      maxLines: 1,
      semanticsLabel: '$hour:${minute.toString().padLeft(2, '0')}',
    );
  }
}

/// Буквы дней недели, активные — светлые.
class DayLetters extends StatelessWidget {
  const DayLetters({super.key, required this.days, this.dim = false});
  final Set<int> days;
  final bool dim;

  static const _letters = ['П', 'В', 'С', 'Ч', 'П', 'С', 'В'];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++)
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: Text(
              _letters[i],
              style: T.ui(
                12,
                weight: FontWeight.w700,
                color: days.contains(i + 1) ? (dim ? C.mist : C.brass) : C.mistDeep.withValues(alpha: 0.6),
              ),
            ),
          ),
      ],
    );
  }
}

/// Пунктирная линия-«отточие» между названием и суммой в чеке.
class Leader extends StatelessWidget {
  const Leader({super.key, this.color = C.inkSoft});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _LeaderPainter(color), size: const Size(double.infinity, 10));
}

class _LeaderPainter extends CustomPainter {
  _LeaderPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color.withValues(alpha: 0.55);
    for (var x = 2.0; x < size.width - 2; x += 5) {
      canvas.drawCircle(Offset(x, size.height - 2), 0.8, p);
    }
  }

  @override
  bool shouldRepaint(_LeaderPainter old) => old.color != color;
}

/// Показать короткое сообщение внизу.
void toast(BuildContext context, String text) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(content: Text(text), duration: const Duration(seconds: 3)));
}

/// Колонка со Spacer'ами, которая на маленьком экране не ломается, а прокручивается.
class FitOrScroll extends StatelessWidget {
  const FitOrScroll({super.key, required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(0, c.maxHeight - padding.vertical)),
          child: IntrinsicHeight(child: child),
        ),
      ),
    );
  }
}

/// Уважать системную настройку «уменьшить движение».
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
