import 'dart:math' as math;

/// Считает шаги по акселерометру: пик модуля ускорения выше порога,
/// не чаще одного шага за [minInterval]. Работает без отдельного датчика шагов
/// и без разрешения на физическую активность.
class StepDetector {
  StepDetector({this.threshold = 1.6, this.minInterval = const Duration(milliseconds: 280)});

  /// Насколько модуль ускорения (м/с², без гравитации) должен превысить среднее.
  final double threshold;
  final Duration minInterval;

  int steps = 0;
  double _avg = 0;
  double _prev = 0;
  bool _rising = false;
  Duration? _lastStepAt;
  bool _primed = false;

  /// Подать отсчёт акселерометра (с гравитацией) и время от начала.
  /// Возвращает true, если засчитан новый шаг.
  bool add(double x, double y, double z, Duration t) {
    final mag = math.sqrt(x * x + y * y + z * z);
    if (!_primed) {
      _avg = mag;
      _prev = mag;
      _primed = true;
      return false;
    }
    // Медленное среднее убирает гравитацию и наклон телефона.
    _avg = _avg * 0.9 + mag * 0.1;
    final v = mag - _avg;
    var counted = false;
    if (v < _prev && _rising && _prev > threshold) {
      final last = _lastStepAt;
      if (last == null || t - last >= minInterval) {
        steps++;
        _lastStepAt = t;
        counted = true;
      }
    }
    _rising = v > _prev;
    _prev = v;
    return counted;
  }

  void reset() {
    steps = 0;
    _primed = false;
    _rising = false;
    _lastStepAt = null;
  }
}
