import 'dart:async';

import 'alarm_engine.dart';

AlarmEngine createEngine() => MemoryAlarmEngine();

/// Будильник на таймерах. Для веб-превью и тестов: звонит, только пока открыта вкладка.
class MemoryAlarmEngine implements AlarmEngine {
  final _ringing = StreamController<Set<int>>.broadcast();
  final _timers = <int, Timer>{};
  final scheduled = <int, DateTime>{};
  final Set<int> _now = {};

  @override
  Future<void> init() async {}

  @override
  Set<int> get ringingNow => Set.unmodifiable(_now);

  @override
  Stream<Set<int>> get ringing => _ringing.stream;

  @override
  Future<void> schedule({required int id, required DateTime at, required String title, required String body}) async {
    _timers.remove(id)?.cancel();
    _now.remove(id);
    scheduled[id] = at;
    final delay = at.difference(DateTime.now());
    _timers[id] = Timer(delay.isNegative ? Duration.zero : delay, () => ring(id));
  }

  /// Заставить будильник зазвонить сейчас.
  void ring(int id) {
    _now.add(id);
    _ringing.add(ringingNow);
  }

  @override
  Future<void> cancel(int id) async {
    _timers.remove(id)?.cancel();
    scheduled.remove(id);
    if (_now.remove(id)) _ringing.add(ringingNow);
  }

  @override
  Future<List<String>> ensurePermissions() async => const [];

  /// Снять все таймеры (тесты).
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
  }
}
