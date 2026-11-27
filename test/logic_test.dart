import 'dart:convert';
import 'dart:math';

import 'package:dorogoy_son/model/alarm.dart';
import 'package:dorogoy_son/model/app_data.dart';
import 'package:dorogoy_son/model/money.dart';
import 'package:dorogoy_son/model/morning.dart';
import 'package:dorogoy_son/model/step_detector.dart';
import 'package:dorogoy_son/model/summary.dart';
import 'package:dorogoy_son/model/tariff.dart';
import 'package:dorogoy_son/services/alarm_engine_web.dart';
import 'package:dorogoy_son/services/store.dart';
import 'package:dorogoy_son/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  _Clock(this.t);
  DateTime t;
  DateTime call() => t;
  void advance(Duration d) => t = t.add(d);
}

Future<(AppState, _Clock, MemoryAlarmEngine, MemoryStore)> _app({DateTime? start}) async {
  final clock = _Clock(start ?? DateTime(2026, 11, 27, 22, 0)); // пятница, 22:00
  final engine = MemoryAlarmEngine();
  final store = MemoryStore();
  final s = AppState(engine: engine, store: store, clock: clock.call, random: Random(1));
  await s.load();
  await s.completeOnboarding();
  await s.topUp(startBalance);
  return (s, clock, engine, store);
}

/// Пополнение, с которого начинается каждый сценарий (подарка при онбординге больше нет).
const startBalance = 300;

void main() {
  group('nextOccurrence', () {
    final fri22 = DateTime(2026, 11, 27, 22, 0);
    test('разовый — завтра, если время уже прошло', () {
      expect(nextOccurrence(7, 30, {}, fri22), DateTime(2026, 11, 28, 7, 30));
    });
    test('разовый — сегодня, если время впереди', () {
      expect(nextOccurrence(23, 15, {}, fri22), DateTime(2026, 11, 27, 23, 15));
    });
    test('по будням с вечера пятницы — понедельник', () {
      expect(nextOccurrence(7, 0, {1, 2, 3, 4, 5}, fri22), DateTime(2026, 11, 30, 7, 0));
    });
    test('ровно в момент звонка берётся следующий', () {
      expect(nextOccurrence(22, 0, {5}, fri22), DateTime(2026, 12, 4, 22, 0));
    });
    test('через конец месяца', () {
      expect(nextOccurrence(6, 0, {}, DateTime(2026, 11, 30, 23, 0)), DateTime(2026, 12, 1, 6, 0));
    });
  });

  group('FineSplit', () {
    test('части всегда дают сумму', () {
      for (var a = 1; a <= 1000; a++) {
        expect(FineSplit.of(a).total, a, reason: 'amount $a');
      }
    });
    test('50 ₽: магазину 8, приюту 29, сервису 13', () {
      final s = FineSplit.of(50);
      expect([s.store, s.shelter, s.service], [8, 29, 13]);
    });
    test('199 ₽: приюту 118', () => expect(FineSplit.of(199).shelter, 118));
  });

  group('утро', () {
    test('онбординг + пополнение', () async {
      final (s, _, _, _) = await _app();
      expect(s.balance, startBalance);
      expect(s.data.qrSecret, startsWith('DOROGOYSON:1:'));
    });

    test('звонок → отложить → снова звонок → выключить', () async {
      final (s, clock, engine, _) = await _app();
      final a = await s.addAlarm(hour: 7, minute: 30, days: {1, 2, 3, 4, 5, 6, 7});
      expect(engine.scheduled[a.id], DateTime(2026, 11, 28, 7, 30));
      expect(s.dueAlarms, isEmpty);

      clock.t = DateTime(2026, 11, 28, 7, 30);
      engine.ring(a.id);
      expect(s.isDue(a.id), isTrue);

      await s.snooze(a.id);
      expect(s.balance, startBalance - Tariff.soft.snooze);
      expect(engine.scheduled[a.id], DateTime(2026, 11, 28, 7, 40));
      expect(s.isDue(a.id), isFalse);
      final snoozed = s.alarm(a.id)!;
      expect(snoozed.inSession, isTrue);
      expect(snoozed.snoozeCount, 1);
      expect(s.lockReason(snoozed), isNotNull);
      expect(() => s.setEnabled(a.id, false), throwsA(isA<ActionRefused>()));

      clock.t = DateTime(2026, 11, 28, 7, 40);
      engine.ring(a.id);
      await s.dismiss(a.id);
      expect(s.balance, startBalance - Tariff.soft.snooze - Tariff.soft.dismiss);
      final after = s.alarm(a.id)!;
      expect(after.inSession, isFalse);
      expect(after.nextFireAt, DateTime(2026, 11, 29, 7, 30));
      expect(engine.scheduled[a.id], DateTime(2026, 11, 29, 7, 30));
    });

    test('честный подъём бесплатный, разовый будильник выключается', () async {
      final (s, clock, engine, _) = await _app();
      final a = await s.addAlarm(hour: 7, minute: 0);
      clock.t = DateTime(2026, 11, 28, 7, 0, 20);
      engine.ring(a.id);
      final e = await s.wake(a.id);
      expect(e.amount, 0);
      expect(e.action, MorningAction.woke);
      expect(s.balance, startBalance);
      expect(s.alarm(a.id)!.enabled, isFalse);
      expect(engine.scheduled.containsKey(a.id), isFalse);
    });

    test('нельзя заплатить больше, чем на балансе', () async {
      final (s, clock, engine, _) = await _app();
      await s.setTariff(Tariff.hard);
      final a = await s.addAlarm(hour: 7, minute: 0, days: {6});
      clock.t = DateTime(2026, 11, 28, 7, 0);
      engine.ring(a.id);
      expect(s.canAfford(Tariff.hard.dismiss), isFalse);
      await expectLater(s.dismiss(a.id), throwsA(isA<ActionRefused>()));
      expect(s.balance, startBalance);
      expect(s.isDue(a.id), isTrue);
    });

    test('нельзя заплатить за будильник, который не звонит', () async {
      final (s, _, _, _) = await _app();
      final a = await s.addAlarm(hour: 7, minute: 0);
      await expectLater(s.snooze(a.id), throwsA(isA<ActionRefused>()));
      expect(s.balance, startBalance);
    });

    test('прозвонил и никто не подтвердил за 30 минут — штраф как за выключение', () async {
      final (s, clock, engine, _) = await _app();
      final a = await s.addAlarm(hour: 7, minute: 0, days: {6, 7});
      // Телефон был выключен: движок не звонит, приложение открыли в 7:31.
      clock.t = DateTime(2026, 11, 28, 7, 31);
      await s.reconcile();
      expect(s.balance, startBalance - Tariff.soft.dismiss);
      expect(s.notices, hasLength(1));
      expect(s.notices.first.entry.action, MorningAction.missed);
      expect(s.alarm(a.id)!.nextFireAt, DateTime(2026, 11, 29, 7, 0));
      expect(engine.scheduled[a.id], DateTime(2026, 11, 29, 7, 0));
      // Повторная сверка не списывает второй раз.
      await s.reconcile();
      expect(s.balance, startBalance - Tariff.soft.dismiss);
    });

    test('в первые 30 минут прозвонивший будильник ждёт решения', () async {
      final (s, clock, _, _) = await _app();
      final a = await s.addAlarm(hour: 7, minute: 0);
      clock.t = DateTime(2026, 11, 28, 7, 10);
      await s.reconcile();
      expect(s.isDue(a.id), isTrue);
      expect(s.balance, startBalance);
    });

    test('штраф за неподтверждение может увести баланс в минус', () async {
      final (s, clock, _, _) = await _app();
      await s.setTariff(Tariff.hard);
      await s.addAlarm(hour: 7, minute: 0);
      clock.t = DateTime(2026, 11, 28, 9, 0);
      await s.reconcile();
      expect(s.balance, startBalance - Tariff.hard.dismiss);
    });
  });

  group('тариф', () {
    test('дороже — сразу, дешевле — с понедельника', () async {
      final (s, clock, _, _) = await _app();
      await s.setTariff(Tariff.serious);
      expect(s.tariff, Tariff.serious);
      await s.setTariff(Tariff.soft);
      expect(s.tariff, Tariff.serious);
      expect(s.data.pendingTariffFrom, DateTime(2026, 11, 30));
      clock.t = DateTime(2026, 11, 29, 23, 59);
      await s.reconcile();
      expect(s.tariff, Tariff.serious);
      clock.t = DateTime(2026, 11, 30, 0, 0);
      await s.reconcile();
      expect(s.tariff, Tariff.soft);
      expect(s.data.pendingTariff, isNull);
    });

    test('nextMonday', () {
      expect(nextMonday(DateTime(2026, 11, 30, 10)), DateTime(2026, 12, 7)); // пн → следующий пн
      expect(nextMonday(DateTime(2026, 12, 6, 23)), DateTime(2026, 12, 7)); // вс → завтра
    });
  });

  group('сохранение', () {
    test('состояние переживает перезапуск', () async {
      final (s, clock, engine, store) = await _app();
      final a = await s.addAlarm(hour: 6, minute: 45, days: {1, 3}, label: 'Зал');
      await s.topUp(500);
      final s2 = AppState(engine: MemoryAlarmEngine(), store: store, clock: clock.call);
      await s2.load();
      expect(s2.balance, startBalance + 500);
      expect(s2.alarm(a.id)!.label, 'Зал');
      expect(s2.alarm(a.id)!.days, {1, 3});
      expect(s2.data.onboarded, isTrue);
      expect(engine.scheduled, isNotEmpty);
    });

    test('битые данные — чистый старт без падения', () async {
      final s = AppState(engine: MemoryAlarmEngine(), store: MemoryStore('{не json'));
      await s.load();
      expect(s.loaded, isTrue);
      expect(s.data.onboarded, isFalse);
    });

    test('JSON круговой', () {
      final d = AppData(
        qrSecret: 'x',
        tariff: Tariff.hard,
        alarms: [
          AlarmDef(
            id: 3,
            hour: 1,
            minute: 2,
            days: {7},
            nextFireAt: DateTime(2026, 1, 1, 1, 2),
            sessionStartedAt: DateTime(2026, 1, 1),
          ),
        ],
      );
      final back = AppData.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
      expect(back.tariff, Tariff.hard);
      expect(back.alarms.single.sessionStartedAt, DateTime(2026, 1, 1));
    });
  });

  group('QR', () {
    test('засчитывается только свой код', () async {
      final (s, _, _, _) = await _app();
      expect(s.isMyQr(s.data.qrSecret), isTrue);
      expect(s.isMyQr('https://example.com'), isFalse);
      expect(s.isMyQr(null), isFalse);
    });

    test('новый код включается только после скана, до этого работает старый', () async {
      final (s, _, _, _) = await _app();
      final old = s.data.qrSecret;
      final fresh = await s.startQrRegeneration();
      expect(fresh, isNot(old));
      expect(s.isMyQr(old), isTrue, reason: 'старая распечатка ещё висит');
      expect(s.isMyQr(fresh), isFalse);
      await expectLater(s.confirmQrRegeneration(old), throwsA(isA<ActionRefused>()));
      await s.confirmQrRegeneration(fresh);
      expect(s.isMyQr(fresh), isTrue);
      expect(s.isMyQr(old), isFalse);
      expect(s.data.pendingQrSecret, isNull);
    });

    test('отмена смены кода оставляет старый', () async {
      final (s, _, _, _) = await _app();
      final old = s.data.qrSecret;
      await s.startQrRegeneration();
      await s.cancelQrRegeneration();
      expect(s.data.pendingQrSecret, isNull);
      expect(s.isMyQr(old), isTrue);
    });
  });

  group('онбординг через скан распечатки', () {
    test('чужой код не пускает, свой — пускает; подарка нет', () async {
      final s = AppState(engine: MemoryAlarmEngine(), store: MemoryStore(), clock: () => DateTime(2026, 11, 27, 22));
      await s.load();
      final code = await s.ensureQrSecret();
      await expectLater(s.finishOnboardingWithScan('чужой'), throwsA(isA<ActionRefused>()));
      expect(s.data.onboarded, isFalse);
      await s.finishOnboardingWithScan(code);
      expect(s.data.onboarded, isTrue);
      expect(s.balance, 0);
    });

    test('код онбординга сохраняется до скана (распечатка не устареет после перезапуска)', () async {
      final store = MemoryStore();
      final s = AppState(engine: MemoryAlarmEngine(), store: store);
      await s.load();
      final code = await s.ensureQrSecret();
      final s2 = AppState(engine: MemoryAlarmEngine(), store: store);
      await s2.load();
      expect(s2.data.qrSecret, code);
    });
  });

  group('сначала деньги, потом будильник', () {
    Future<(AppState, _Clock)> fresh() async {
      final clock = _Clock(DateTime(2026, 11, 27, 22, 0));
      final s = AppState(engine: MemoryAlarmEngine(), store: MemoryStore(), clock: clock.call);
      await s.load();
      await s.completeOnboarding();
      return (s, clock);
    }

    test('без пополнения будильник и проверку звонка не поставить', () async {
      final (s, _) = await fresh();
      expect(s.alarmsBlockedReason, isNotNull);
      await expectLater(s.addAlarm(hour: 7, minute: 0), throwsA(isA<ActionRefused>()));
      await expectLater(s.testAlarm(), throwsA(isA<ActionRefused>()));
      expect(s.alarms, isEmpty);
      await s.topUp(100);
      expect(s.alarmsBlockedReason, isNull);
      await s.addAlarm(hour: 7, minute: 0);
      expect(s.alarms, hasLength(1));
    });

    test('в долгу новые будильники не включаются, выключать можно', () async {
      final (s, clock) = await fresh();
      await s.topUp(100);
      await s.setTariff(Tariff.hard);
      final a = await s.addAlarm(hour: 7, minute: 0, days: {6, 7});
      final b = await s.addAlarm(hour: 9, minute: 0, days: {6, 7});
      await s.setEnabled(b.id, false);
      clock.t = DateTime(2026, 11, 28, 7, 40); // не подтвердил подъём → штраф 500 ₽, долг 400 ₽
      await s.reconcile();
      expect(s.balance, 100 - Tariff.hard.dismiss);
      expect(s.alarmsBlockedReason, contains('долг'));
      await expectLater(s.setEnabled(b.id, true), throwsA(isA<ActionRefused>()));
      await s.setEnabled(a.id, false);
      expect(s.alarm(a.id)!.enabled, isFalse);
    });
  });

  group('итоги месяца', () {
    LedgerEntry m(int no, DateTime at, MorningAction a, int amount) =>
        LedgerEntry(no: no, at: at, kind: EntryKind.morning, amount: amount, action: a);

    test('отметка дня — по худшему действию, деньги — по чекам', () {
      final entries = [
        m(1, DateTime(2026, 11, 3, 7, 0), MorningAction.snoozed, 30),
        m(2, DateTime(2026, 11, 3, 7, 10), MorningAction.woke, 0),
        m(3, DateTime(2026, 11, 4, 7, 0), MorningAction.dismissed, 50),
        m(4, DateTime(2026, 11, 5, 7, 0), MorningAction.woke, 0),
        m(5, DateTime(2026, 12, 1, 7, 0), MorningAction.dismissed, 50),
        LedgerEntry(no: 6, at: DateTime(2026, 11, 6), kind: EntryKind.topUp, amount: 300),
      ];
      final s = MonthSummary.of(entries, 2026, 11);
      expect(s.marks, {3: DayMark.snoozed, 4: DayMark.gaveUp, 5: DayMark.clean});
      expect(s.paid, 80);
      expect(s.shelter, FineSplit.of(30).shelter + FineSplit.of(50).shelter);
      expect(s.count(MorningAction.snoozed), 1);
      expect(s.cleanMornings, 1);
    });

    test('серия честных утр', () {
      final entries = [
        m(1, DateTime(2026, 11, 20, 7), MorningAction.dismissed, 50),
        m(2, DateTime(2026, 11, 21, 7), MorningAction.woke, 0),
        m(3, DateTime(2026, 11, 22, 7), MorningAction.woke, 0),
        m(4, DateTime(2026, 11, 23, 7), MorningAction.woke, 0),
      ];
      expect(cleanStreak(entries), 3);
      expect(cleanStreak([]), 0);
    });
  });

  group('шаги', () {
    test('ходьба ~2 шага в секунду даёт 20 шагов за 10 секунд', () {
      final d = StepDetector();
      const hz = 50;
      for (var i = 0; i < hz * 10; i++) {
        final t = i / hz;
        final bounce = 3.0 * sin(2 * pi * 2 * t); // 2 Гц
        d.add(0.3, 9.81 + bounce, 0.5, Duration(milliseconds: (t * 1000).round()));
      }
      expect(d.steps, inInclusiveRange(18, 21));
    });

    test('телефон лежит — шагов нет', () {
      final d = StepDetector();
      final r = Random(3);
      for (var i = 0; i < 500; i++) {
        d.add(r.nextDouble() * 0.1, 9.81 + r.nextDouble() * 0.1, 0, Duration(milliseconds: i * 20));
      }
      expect(d.steps, 0);
    });

    test('тряска чаще 3,5 раза в секунду не засчитывается каждая', () {
      final d = StepDetector();
      const hz = 100;
      for (var i = 0; i < hz * 5; i++) {
        final t = i / hz;
        d.add(0, 9.81 + 4 * sin(2 * pi * 8 * t), 0, Duration(milliseconds: (t * 1000).round()));
      }
      expect(d.steps, lessThanOrEqualTo(18));
    });
  });
}
