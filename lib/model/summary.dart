import 'money.dart';
import 'morning.dart';

/// Как прошло утро одного дня — по худшему действию.
enum DayMark { clean, snoozed, gaveUp }

class MonthSummary {
  MonthSummary._({
    required this.year,
    required this.month,
    required this.marks,
    required this.counts,
    required this.paid,
    required this.shelter,
    required this.service,
    required this.store,
  });

  final int year;
  final int month;

  /// День месяца → отметка. Дни без будильника отсутствуют.
  final Map<int, DayMark> marks;
  final Map<MorningAction, int> counts;
  final int paid;
  final int shelter;
  final int service;
  final int store;

  int count(MorningAction a) => counts[a] ?? 0;
  int get mornings => marks.length;
  int get cleanMornings => marks.values.where((m) => m == DayMark.clean).length;
  double get feedKg => shelter / feedRubPerKg;
  bool get isEmpty => marks.isEmpty;

  factory MonthSummary.of(List<LedgerEntry> entries, int year, int month) {
    final marks = <int, DayMark>{};
    final counts = <MorningAction, int>{};
    var paid = 0, shelter = 0, service = 0, store = 0;
    for (final e in entries) {
      if (e.kind != EntryKind.morning || e.action == null) continue;
      if (e.at.year != year || e.at.month != month) continue;
      final a = e.action!;
      counts[a] = (counts[a] ?? 0) + 1;
      final mark = _markOf(a);
      final prev = marks[e.at.day];
      if (prev == null || mark.index > prev.index) marks[e.at.day] = mark;
      if (e.amount > 0) {
        final s = FineSplit.of(e.amount);
        paid += e.amount;
        shelter += s.shelter;
        service += s.service;
        store += s.store;
      }
    }
    return MonthSummary._(
      year: year,
      month: month,
      marks: marks,
      counts: counts,
      paid: paid,
      shelter: shelter,
      service: service,
      store: store,
    );
  }

  static DayMark _markOf(MorningAction a) => switch (a) {
    MorningAction.woke => DayMark.clean,
    MorningAction.snoozed => DayMark.snoozed,
    MorningAction.dismissed || MorningAction.missed => DayMark.gaveUp,
  };
}

/// Сколько последних утр подряд закончились честным подъёмом без переносов.
int cleanStreak(List<LedgerEntry> entries) {
  final byDay = <DateTime, DayMark>{};
  for (final e in entries) {
    if (e.kind != EntryKind.morning || e.action == null) continue;
    final d = DateTime(e.at.year, e.at.month, e.at.day);
    final m = MonthSummary._markOf(e.action!);
    final prev = byDay[d];
    if (prev == null || m.index > prev.index) byDay[d] = m;
  }
  final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
  var streak = 0;
  for (final d in days) {
    if (byDay[d] != DayMark.clean) break;
    streak++;
  }
  return streak;
}
