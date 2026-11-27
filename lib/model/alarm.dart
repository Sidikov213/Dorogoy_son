/// Будильник, как его задал пользователь.
class AlarmDef {
  const AlarmDef({
    required this.id,
    required this.hour,
    required this.minute,
    this.days = const {},
    this.label = '',
    this.enabled = true,
    this.nextFireAt,
    this.snoozeCount = 0,
    this.sessionStartedAt,
  });

  final int id;
  final int hour;
  final int minute;

  /// Дни недели 1..7 (пн..вс). Пусто — один раз.
  final Set<int> days;
  final String label;
  final bool enabled;

  /// Когда будильник зазвонит в следующий раз (с учётом «Отложить»).
  final DateTime? nextFireAt;

  /// Сколько раз отложили в текущем утре.
  final int snoozeCount;

  /// Время первого звонка текущего утра. Не null — утро ещё не закрыто:
  /// будильник отложен, и менять или выключать его нельзя.
  final DateTime? sessionStartedAt;

  bool get isRepeating => days.isNotEmpty;
  bool get inSession => sessionStartedAt != null;

  AlarmDef copyWith({
    int? hour,
    int? minute,
    Set<int>? days,
    String? label,
    bool? enabled,
    DateTime? Function()? nextFireAt,
    int? snoozeCount,
    DateTime? Function()? sessionStartedAt,
  }) {
    return AlarmDef(
      id: id,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      days: days ?? this.days,
      label: label ?? this.label,
      enabled: enabled ?? this.enabled,
      nextFireAt: nextFireAt != null ? nextFireAt() : this.nextFireAt,
      snoozeCount: snoozeCount ?? this.snoozeCount,
      sessionStartedAt: sessionStartedAt != null ? sessionStartedAt() : this.sessionStartedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'hour': hour,
    'minute': minute,
    'days': (days.toList()..sort()),
    'label': label,
    'enabled': enabled,
    'nextFireAt': nextFireAt?.toIso8601String(),
    'snoozeCount': snoozeCount,
    'sessionStartedAt': sessionStartedAt?.toIso8601String(),
  };

  factory AlarmDef.fromJson(Map<String, dynamic> j) => AlarmDef(
    id: j['id'] as int,
    hour: j['hour'] as int,
    minute: j['minute'] as int,
    days: {for (final d in (j['days'] as List? ?? const [])) d as int},
    label: j['label'] as String? ?? '',
    enabled: j['enabled'] as bool? ?? true,
    nextFireAt: _date(j['nextFireAt']),
    snoozeCount: j['snoozeCount'] as int? ?? 0,
    sessionStartedAt: _date(j['sessionStartedAt']),
  );
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

/// Ближайшее срабатывание после [now] для времени [hour]:[minute] по дням [days].
DateTime nextOccurrence(int hour, int minute, Set<int> days, DateTime now) {
  for (var i = 0; i <= 7; i++) {
    final c = DateTime(now.year, now.month, now.day + i, hour, minute);
    if (!c.isAfter(now)) continue;
    if (days.isEmpty || days.contains(c.weekday)) return c;
  }
  // Недостижимо при непустом наборе дней 1..7, но на всякий случай.
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}
