import 'alarm_engine_native.dart' if (dart.library.js_interop) 'alarm_engine_web.dart' as impl;

/// Что умеет системный будильник. На Android — пакет alarm, в вебе — таймеры
/// для превью дизайна.
abstract class AlarmEngine {
  Future<void> init();

  /// Поставить (или переставить) звонок с id на время [at].
  Future<void> schedule({required int id, required DateTime at, required String title, required String body});

  /// Остановить звонок и снять расписание.
  Future<void> cancel(int id);

  /// Какие будильники звонят прямо сейчас.
  Set<int> get ringingNow;
  Stream<Set<int>> get ringing;

  /// Попросить разрешения (уведомления, точные будильники). Возвращает список
  /// того, что не выдали, человеческими словами.
  Future<List<String>> ensurePermissions();

  static AlarmEngine create() => impl.createEngine();
}
