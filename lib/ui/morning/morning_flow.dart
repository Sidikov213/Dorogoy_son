import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../model/alarm.dart';
import '../../model/money.dart';
import '../../model/morning.dart';
import '../../model/step_detector.dart';
import '../../model/summary.dart';
import '../../model/tariff.dart';
import '../../state/app_state.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../receipt.dart';
import '../scanner/qr_view.dart';
import '../slide_to_pay.dart';
import '../stamp.dart';
import '../theme.dart';

enum MorningStep { ring, scan, steps, result }

/// Всё утро от звонка до чека. Показывается поверх приложения, пока не нажмут «Готово».
class MorningFlow extends StatefulWidget {
  const MorningFlow({super.key, required this.alarmId, required this.onDone, this.initialStep, this.initialResult});

  final int alarmId;
  final VoidCallback onDone;
  final MorningStep? initialStep;
  final LedgerEntry? initialResult;

  @override
  State<MorningFlow> createState() => _MorningFlowState();
}

class _MorningFlowState extends State<MorningFlow> {
  late MorningStep _step = widget.initialStep ?? MorningStep.ring;
  late LedgerEntry? _result = widget.initialResult;
  String? _error;
  bool _paying = false;
  bool _closing = false;

  void _go(MorningStep s) => setState(() {
    _error = null;
    _step = s;
  });

  Future<void> _pay(Future<LedgerEntry> Function(int) action) async {
    _paying = true;
    try {
      final e = await action(widget.alarmId);
      if (!mounted) return;
      setState(() {
        _result = e;
        _step = MorningStep.result;
      });
    } on ActionRefused catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Не получилось: $e');
    } finally {
      _paying = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alarm = state.alarm(widget.alarmId);
    // Будильник закрыли в другом месте (например, штраф за неподтверждение).
    if (!_paying && !_closing && _step != MorningStep.result && (alarm == null || !state.isDue(widget.alarmId))) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone());
    }
    final Widget page = switch (_step) {
      MorningStep.ring => _RingPage(
        key: const ValueKey('ring'),
        alarm: alarm,
        error: _error,
        onWake: () => _go(MorningStep.scan),
        onSnooze: () => _pay(state.snooze),
        onDismiss: () => _pay(state.dismiss),
      ),
      MorningStep.scan => _ScanPage(
        key: const ValueKey('scan'),
        onBack: () => _go(MorningStep.ring),
        onFound: () => _go(MorningStep.steps),
      ),
      MorningStep.steps => _StepsPage(
        key: const ValueKey('steps'),
        onBack: () => _go(MorningStep.ring),
        onDone: () => _pay(state.wake),
        error: _error,
      ),
      MorningStep.result =>
        _result == null
            ? const SizedBox.shrink()
            : (_result!.action == MorningAction.woke
                  ? _WokePage(key: const ValueKey('woke'), entry: _result!, onDone: widget.onDone)
                  : _PaidPage(key: const ValueKey('paid'), entry: _result!, alarm: alarm, onDone: widget.onDone)),
    };
    return Material(
      color: C.night,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 380),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween(begin: 0.985, end: 1.0).animate(a), child: child),
        ),
        child: page,
      ),
    );
  }
}

// ───────────────────────── звонок ─────────────────────────

class _RingPage extends StatefulWidget {
  const _RingPage({
    super.key,
    required this.alarm,
    required this.onWake,
    required this.onSnooze,
    required this.onDismiss,
    this.error,
  });
  final AlarmDef? alarm;
  final VoidCallback onWake;
  final Future<void> Function() onSnooze;
  final Future<void> Function() onDismiss;
  final String? error;

  @override
  State<_RingPage> createState() => _RingPageState();
}

class _RingPageState extends State<_RingPage> with SingleTickerProviderStateMixin {
  late final Timer _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _pulse.value = 1;
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _tick.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = state.now;
    final t = state.tariff;
    final balance = state.balance;
    final a = widget.alarm;
    final snoozes = a?.snoozeCount ?? 0;
    final size = MediaQuery.sizeOf(context);
    final timeSize = (size.width * 0.5).clamp(96.0, 210.0);

    String? lack(int price) => balance >= price ? null : 'Не хватает ${F.rub(price - balance)}';

    return ColoredBox(
      color: C.paper,
      child: Stack(
        children: [
          const Positioned.fill(child: Grain(opacity: 0.06, dark: true)),
          SafeArea(
            child: FitOrScroll(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      FadeTransition(
                        opacity: Tween(begin: 0.25, end: 1.0).animate(_pulse),
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: C.ember, shape: BoxShape.circle),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('ДОРОГОЙ СОН ЗВОНИТ', style: T.kicker(color: C.inkSoft)),
                      ),
                      Text('на счёте ${F.rub(balance)}', style: T.mono(12, color: C.inkSoft)),
                    ],
                  ),
                  const Spacer(flex: 2),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 34),
                        child: FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: BigTime(
                            hour: now.hour,
                            minute: now.minute,
                            size: timeSize,
                            color: C.ink,
                            colonColor: C.ember,
                          ),
                        ),
                      ),
                      Positioned(
                        right: -6,
                        top: -18,
                        child: RotatingStamp(
                          text: 'ПОДЪЁМ · ВСТАВАЙ · ПОДЪЁМ · ВСТАВАЙ · ',
                          size: 104,
                          color: C.ember,
                          center: Text('₽', style: T.display(38, color: C.ember)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Text(
                    a == null || a.label.isEmpty ? 'Пора вставать.' : a.label,
                    style: T.serif(34, color: C.ink, italic: true, weight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    snoozes == 0
                        ? 'Встанешь — бесплатно. Поспишь — заплатишь.'
                        : 'Уже отложено ${snoozes == 1 ? 'один раз' : '$snoozes ${F.plural(snoozes, 'раз', 'раза', 'раз')}'}: ${F.rub(snoozes * t.snooze)}.',
                    style: T.ui(15, color: C.inkSoft),
                  ),
                  const Spacer(flex: 3),
                  if (widget.error != null) ...[
                    Text(
                      widget.error!,
                      style: T.ui(14, color: C.emberDeep, weight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                  ],
                  BigButton(
                    label: 'Я встал',
                    trailing: '0 ₽',
                    background: C.ink,
                    foreground: C.paper,
                    height: 72,
                    onTap: widget.onWake,
                  ),
                  const SizedBox(height: 12),
                  SlideToPay(
                    label: 'Ещё $snoozeMinutes минут',
                    price: F.rub(t.snooze),
                    disabledText: lack(t.snooze),
                    onConfirmed: widget.onSnooze,
                  ),
                  const SizedBox(height: 10),
                  SlideToPay(
                    label: 'Выключить совсем',
                    price: F.rub(t.dismiss),
                    filled: true,
                    disabledText: lack(t.dismiss),
                    onConfirmed: widget.onDismiss,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '70% штрафов после комиссии магазина — приюту для животных',
                    textAlign: TextAlign.center,
                    style: T.ui(12, color: C.inkSoft),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── QR ─────────────────────────

class _ScanPage extends StatefulWidget {
  const _ScanPage({super.key, required this.onBack, required this.onFound});
  final VoidCallback onBack;
  final VoidCallback onFound;

  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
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
    final state = AppScope.read(context);
    if (state.isMyQr(raw)) {
      _done = true;
      HapticFeedback.mediumImpact();
      widget.onFound();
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
    final demo = AppScope.of(context).data.demoMode;
    return NightBackdrop(
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StepHeader(step: 1, onBack: widget.onBack),
              const SizedBox(height: 22),
              Text('Найди свой\nQR-код', style: T.display(52)),
              const SizedBox(height: 12),
              Text(
                'Подъём засчитывается только по нему. Он там, где ты его повесил — в ванной или на кухне.',
                style: T.ui(15, color: C.mist),
              ),
              const SizedBox(height: 22),
              Expanded(
                child: Center(
                  child: AspectRatio(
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
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 18),
                              child: Tag('Это не твой код', filled: true),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (demo)
                Center(
                  child: GhostButton(label: 'Пропустить (демо-режим)', color: C.brass, onTap: widget.onFound),
                ),
            ],
          ),
        ),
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

class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.onBack});
  final int step;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GhostButton(label: '← К будильнику', onTap: onBack),
        const Spacer(),
        Kicker('Шаг $step из 2'),
      ],
    );
  }
}

// ───────────────────────── шаги ─────────────────────────

class _StepsPage extends StatefulWidget {
  const _StepsPage({super.key, required this.onBack, required this.onDone, this.error});
  final VoidCallback onBack;
  final Future<void> Function() onDone;
  final String? error;

  @override
  State<_StepsPage> createState() => _StepsPageState();
}

class _StepsPageState extends State<_StepsPage> {
  final _detector = StepDetector();
  StreamSubscription<AccelerometerEvent>? _sub;
  final _watch = Stopwatch()..start();
  bool _noSensor = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    try {
      _sub = accelerometerEventStream(samplingPeriod: SensorInterval.gameInterval).listen(
        (e) {
          if (_finished) return;
          if (_detector.add(e.x, e.y, e.z, _watch.elapsed)) {
            HapticFeedback.selectionClick();
            setState(() {});
            if (_detector.steps >= stepsRequired) _finish();
          }
        },
        onError: (Object _) {
          if (mounted) setState(() => _noSensor = true);
        },
        cancelOnError: true,
      );
    } catch (_) {
      _noSensor = true;
    }
  }

  Future<void> _finish() async {
    if (_finished) return;
    _finished = true;
    _stopSensor();
    HapticFeedback.heavyImpact();
    await widget.onDone();
    if (mounted) setState(() => _finished = false);
  }

  /// Отписка от датчика не должна мешать засчитать подъём, даже если плагин ответил ошибкой.
  void _stopSensor() {
    final sub = _sub;
    _sub = null;
    sub?.cancel().then((_) {}, onError: (Object e) => debugPrint('sensor cancel: $e'));
  }

  @override
  void dispose() {
    _stopSensor();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final demo = AppScope.of(context).data.demoMode;
    final steps = _detector.steps.clamp(0, stepsRequired);
    final progress = steps / stepsRequired;
    return NightBackdrop(
      glow: const Alignment(0, -0.1),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StepHeader(step: 2, onBack: widget.onBack),
              const SizedBox(height: 22),
              Text('Теперь\n$stepsRequired шагов', style: T.display(52)),
              const SizedBox(height: 12),
              Text('Телефон в руке. Просто иди — на кухню, к окну, куда угодно.', style: T.ui(15, color: C.mist)),
              Expanded(
                child: FittedBox(
                  child: SizedBox(
                    width: 250,
                    height: 250,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: progress),
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => CustomPaint(
                        painter: _RingPainter(v),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('$steps', style: T.display(110)),
                              Text('из $stepsRequired', style: T.mono(14, color: C.mist)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.error != null) ...[
                Text(
                  widget.error!,
                  style: T.ui(14, color: C.ember, weight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
              ],
              if (_noSensor)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Датчик движения недоступен. На телефоне шаги считаются сами${demo ? '' : '; для показа включи демо-режим в настройках'}.',
                    style: T.ui(13, color: C.mist),
                  ),
                ),
              if (demo)
                Center(
                  child: GhostButton(label: 'Засчитать шаги (демо-режим)', color: C.brass, onTap: _finish),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value);
  final double value;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final track = Paint()
      ..color = C.nightLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawArc(rect.deflate(8), 0, 6.2832, false, track);
    // Насечки как на циферблате.
    final tick = Paint()
      ..color = C.mistDeep
      ..strokeWidth = 1.4;
    final c = rect.center;
    final r = size.width / 2;
    for (var i = 0; i < stepsRequired; i++) {
      final a = -1.5708 + i * 6.2832 / stepsRequired;
      final done = i < (value * stepsRequired).round();
      tick.color = done ? C.brass : C.mistDeep;
      canvas.drawLine(c + Offset.fromDirection(a, r - 22), c + Offset.fromDirection(a, r - 32), tick);
    }
    final arc = Paint()
      ..shader = const SweepGradient(
        colors: [C.ember, C.brass],
        startAngle: -1.5708,
        endAngle: 4.7124,
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8;
    if (value > 0) canvas.drawArc(rect.deflate(8), -1.5708, 6.2832 * value, false, arc);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value;
}

// ───────────────────────── итог: встал ─────────────────────────

class _WokePage extends StatelessWidget {
  const _WokePage({super.key, required this.entry, required this.onDone});
  final LedgerEntry entry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final streak = cleanStreak(state.data.ledger);
    return NightBackdrop(
      glow: const Alignment(0, -0.55),
      child: SafeArea(
        child: FitOrScroll(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Kicker('Чек №${entry.no.toString().padLeft(4, '0')}', color: C.brass),
              const Spacer(),
              Text('Доброе\nутро.', style: T.display(88)),
              const SizedBox(height: 28),
              Text('Сон обошёлся бесплатно. Так и задумано.', style: T.ui(17, color: C.mist)),
              const SizedBox(height: 28),
              Receipt(
                children: [
                  ReceiptLine('Встал вовремя', F.rub(0), bold: true),
                  ReceiptLine('Честных утр подряд', '$streak'),
                  ReceiptLine('На счёте', F.rub(state.balance)),
                ],
              ),
              const Spacer(),
              BigButton(label: 'Начать день', trailing: '→', onTap: onDone),
            ],
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── итог: заплатил ─────────────────────────

class _PaidPage extends StatelessWidget {
  const _PaidPage({super.key, required this.entry, required this.alarm, required this.onDone});
  final LedgerEntry entry;
  final AlarmDef? alarm;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final split = FineSplit.of(entry.amount);
    final snoozed = entry.action == MorningAction.snoozed;
    final next = alarm?.nextFireAt;
    return NightBackdrop(
      glow: const Alignment(0, -1),
      glowColor: C.ember,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Чек «выезжает» из щели, как из кассового аппарата.
              Container(
                height: 6,
                decoration: BoxDecoration(color: C.nightLine, borderRadius: BorderRadius.circular(3)),
              ),
              Flexible(
                child: ClipRect(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 1, end: 0),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, child) => FractionalTranslation(translation: Offset(0, -v), child: child),
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Receipt(
                        children: [
                          Text(
                            'ДОРОГОЙ СОН',
                            textAlign: TextAlign.center,
                            style: T.mono(15, weight: FontWeight.w600),
                          ),
                          Text(
                            'кассовый чек сна',
                            textAlign: TextAlign.center,
                            style: T.mono(11, color: C.inkSoft),
                          ),
                          const ReceiptRule(),
                          ReceiptLine('Чек №', entry.no.toString().padLeft(4, '0')),
                          ReceiptLine('Время', F.stamp(entry.at)),
                          ReceiptLine('Тариф', state.tariff.title),
                          const ReceiptRule(),
                          ReceiptLine(
                            snoozed ? 'Ещё $snoozeMinutes минут' : 'Выключить совсем',
                            F.rub(entry.amount),
                            bold: true,
                            size: 14,
                          ),
                          ReceiptLine('  приюту, 70%', F.rub(split.shelter), color: C.inkSoft),
                          ReceiptLine('  сервису, 30%', F.rub(split.service), color: C.inkSoft),
                          ReceiptLine('  комиссия магазина', F.rub(split.store), color: C.inkSoft),
                          const ReceiptRule(),
                          ReceiptLine('ИТОГО', F.rub(entry.amount), bold: true, size: 16),
                          ReceiptLine('Остаток на счёте', F.rub(state.balance)),
                          const SizedBox(height: 14),
                          Barcode(seed: entry.no),
                          const SizedBox(height: 8),
                          Text(
                            'ДЕНЬГИ ДЕМО · ВОЗВРАТУ НЕ ПОДЛЕЖАТ',
                            textAlign: TextAlign.center,
                            style: T.mono(10, color: C.inkSoft),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                snoozed
                    ? 'Спи. Разбужу в ${next == null ? 'через $snoozeMinutes минут' : F.time(next)}.'
                    : 'Будильник выключен.',
                style: T.display(40),
              ),
              const SizedBox(height: 8),
              Text(
                snoozed
                    ? 'Следующие $snoozeMinutes минут тоже будут стоить ${F.rub(state.tariff.snooze)}.'
                    : 'Приют получит ${F.rub(split.shelter)}. Спасибо, что проспал.',
                style: T.ui(15, color: C.mist),
              ),
              const SizedBox(height: 20),
              BigButton(label: snoozed ? 'Спать дальше' : 'Готово', onTap: onDone),
            ],
          ),
        ),
      ),
    );
  }
}
