import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../model/alarm.dart';
import '../model/app_data.dart';
import '../model/morning.dart';
import '../model/tariff.dart';
import '../services/alarm_engine.dart';
import '../services/store.dart';

/// Почему действие не выполнено. Текст показывается пользователю.
class ActionRefused implements Exception {
  const ActionRefused(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Сообщение о штрафе, списанном без участия человека (не подтвердил подъём).
class MissedNotice {
  const MissedNotice(this.entry, this.alarm);
  final LedgerEntry entry;
  final AlarmDef alarm;
}

class AppState extends ChangeNotifier {
  AppState({required this.engine, required this.store, DateTime Function()? clock, Random? random})
    : _clock = clock ?? DateTime.now,
      _random = random ?? Random.secure();

  final AlarmEngine engine;
  final Store store;
  final DateTime Function() _clock;
  final Random _random;

  AppData data = AppData();
  bool loaded = false;
  final List<MissedNotice> notices = [];
  StreamSubscription<Set<int>>? _ringSub;
  Timer? _ticker;
  bool _busy = false;

  DateTime get now => _clock();
  int get balance => data.balance;
  Tariff get tariff => data.tariff;
  List<AlarmDef> get alarms =>
      [...data.alarms]..sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));

  // ───────────────────────── загрузка ─────────────────────────

  Future<void> load() async {
    try {
      final raw = await store.read();
      if (raw != null && raw.isNotEmpty) {
        data = AppData.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
      }
    } catch (e) {
      debugPrint('state: cannot read saved data, starting fresh: $e');
      data = AppData();
    }
    try {
      await engine.init();
    } catch (e) {
      debugPrint('alarm engine init failed: $e');
    }
    _ringSub = engine.ringing.listen((_) => _onRingingChanged());
    await reconcile(reschedule: true);
    loaded = true;
    notifyListeners();
  }

  /// Периодическая сверка, пока приложение открыто: обратный отсчёт, штрафы за неподтверждённые утра.
  void startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => reconcile());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _ringSub?.cancel();
    super.dispose();
  }

  void _onRingingChanged() {
    for (final id in engine.ringingNow) {
      if (_find(id) == null) unawaited(engine.cancel(id));
    }
    notifyListeners();
  }

  /// Сверяет будильники с часами: ставит недостающие звонки, применяет
  /// отложенное снижение тарифа и списывает штраф за неподтверждённые утра.
  Future<void> reconcile({bool reschedule = false}) async {
    final t = now;
    var changed = false;
    final pendingFrom = data.pendingTariffFrom;
    if (data.pendingTariff != null && pendingFrom != null && !t.isBefore(pendingFrom)) {
      data.tariff = data.pendingTariff!;
      data.pendingTariff = null;
      data.pendingTariffFrom = null;
      changed = true;
    }
    for (final a in [...data.alarms]) {
      if (!a.enabled) continue;
      final fire = a.nextFireAt;
      if (fire == null) {
        await _replace(a.copyWith(nextFireAt: () => nextOccurrence(a.hour, a.minute, a.days, t)), schedule: true);
        changed = true;
      } else if (!t.isBefore(fire.add(missedAfter)) && !engine.ringingNow.contains(a.id)) {
        await _chargeMissed(a);
        changed = true;
      } else if (reschedule && fire.isAfter(t)) {
        await _schedule(a);
      }
    }
    if (changed) await _save();
    notifyListeners();
  }

  // ───────────────────────── утро ─────────────────────────

  /// Будильники, которые звонят или прозвонили и ждут решения.
  List<AlarmDef> get dueAlarms {
    final t = now;
    return [
      for (final a in data.alarms)
        if (a.enabled && (engine.ringingNow.contains(a.id) || (a.nextFireAt != null && !a.nextFireAt!.isAfter(t)))) a,
    ];
  }

  bool isDue(int id) => dueAlarms.any((a) => a.id == id);

  bool canAfford(int price) => balance >= price;

  /// Честный подъём: QR и шаги пройдены.
  Future<LedgerEntry> wake(int id) => _morning(id, MorningAction.woke, 0);

  /// «Ещё 10 минут» за деньги.
  Future<LedgerEntry> snooze(int id) => _morning(id, MorningAction.snoozed, tariff.snooze);

  /// «Выключить совсем» за деньги.
  Future<LedgerEntry> dismiss(int id) => _morning(id, MorningAction.dismissed, tariff.dismiss);

  Future<LedgerEntry> _morning(int id, MorningAction action, int price) async {
    if (_busy) throw const ActionRefused('Секунду, уже выполняю');
    _busy = true;
    try {
      final a = _find(id);
      if (a == null) throw const ActionRefused('Будильник не найден');
      if (!isDue(id)) throw const ActionRefused('Этот будильник сейчас не звонит');
      if (price > 0 && !canAfford(price)) {
        throw ActionRefused('Не хватает ${price - balance} ₽. Остаётся только встать.');
      }
      final entry = _record(action, price, a.id);
      await engine.cancel(a.id);
      if (action == MorningAction.snoozed) {
        final next = now.add(const Duration(minutes: snoozeMinutes));
        final updated = a.copyWith(
          nextFireAt: () => next,
          snoozeCount: a.snoozeCount + 1,
          sessionStartedAt: () => a.sessionStartedAt ?? a.nextFireAt ?? now,
        );
        await _replace(updated, schedule: true);
      } else {
        await _closeMorning(a);
      }
      await _save();
      notifyListeners();
      return entry;
    } finally {
      _busy = false;
    }
  }

  Future<void> _chargeMissed(AlarmDef a) async {
    final entry = _record(MorningAction.missed, tariff.dismiss, a.id);
    notices.add(MissedNotice(entry, a));
    await engine.cancel(a.id);
    await _closeMorning(a);
  }

  void dismissNotice(MissedNotice n) {
    notices.remove(n);
    notifyListeners();
  }

  /// Утро закрыто: повторяющийся будильник встаёт на следующий день, разовый выключается.
  Future<void> _closeMorning(AlarmDef a) async {
    if (a.isRepeating) {
      await _replace(
        a.copyWith(
          nextFireAt: () => nextOccurrence(a.hour, a.minute, a.days, now),
          snoozeCount: 0,
          sessionStartedAt: () => null,
        ),
        schedule: true,
      );
    } else {
      await _replace(a.copyWith(enabled: false, nextFireAt: () => null, snoozeCount: 0, sessionStartedAt: () => null));
    }
  }

  LedgerEntry _record(MorningAction action, int amount, int alarmId) {
    final e = LedgerEntry(
      no: data.nextReceiptNo,
      at: now,
      kind: EntryKind.morning,
      amount: amount,
      action: action,
      alarmId: alarmId,
    );
    data.ledger.add(e);
    return e;
  }

  // ───────────────────────── будильники ─────────────────────────

  AlarmDef? _find(int id) {
    for (final a in data.alarms) {
      if (a.id == id) return a;
    }
    return null;
  }

  AlarmDef? alarm(int id) => _find(id);

  /// Почему сейчас нельзя ставить или включать будильники, или null.
  /// Штраф списывается с баланса, поэтому без денег на счёте будильник не ставится.
  String? get alarmsBlockedReason {
    if (!data.hasToppedUp) {
      return 'Сначала пополни счёт: штрафы списываются с баланса, без денег будильник не поставить.';
    }
    if (balance <= 0) {
      return 'На счёте ${balance < 0 ? 'долг ${-balance}' : '0'} ₽. Пополни счёт, чтобы ставить будильники.';
    }
    return null;
  }

  void _requireFunds() {
    final reason = alarmsBlockedReason;
    if (reason != null) throw ActionRefused(reason);
  }

  /// Почему будильник сейчас нельзя менять, или null.
  String? lockReason(AlarmDef a) {
    if (isDue(a.id)) return 'Будильник звонит. Сначала реши, что с ним делать.';
    if (a.inSession) return 'Будильник отложен. Менять его можно после подъёма.';
    return null;
  }

  Future<AlarmDef> addAlarm({
    required int hour,
    required int minute,
    Set<int> days = const {},
    String label = '',
  }) async {
    _requireFunds();
    final a = AlarmDef(
      id: data.nextAlarmId,
      hour: hour,
      minute: minute,
      days: days,
      label: label.trim(),
      nextFireAt: nextOccurrence(hour, minute, days, now),
    );
    data.alarms.add(a);
    await _schedule(a);
    await _save();
    notifyListeners();
    return a;
  }

  Future<void> updateAlarm(
    int id, {
    required int hour,
    required int minute,
    required Set<int> days,
    required String label,
  }) async {
    final a = _require(id);
    _requireFunds();
    final updated = a.copyWith(
      hour: hour,
      minute: minute,
      days: days,
      label: label.trim(),
      enabled: true,
      nextFireAt: () => nextOccurrence(hour, minute, days, now),
    );
    await _replace(updated, schedule: true);
    await _save();
    notifyListeners();
  }

  Future<void> setEnabled(int id, bool enabled) async {
    final a = _require(id);
    if (a.enabled == enabled) return;
    if (enabled) {
      _requireFunds();
      await _replace(
        a.copyWith(enabled: true, nextFireAt: () => nextOccurrence(a.hour, a.minute, a.days, now)),
        schedule: true,
      );
    } else {
      await engine.cancel(a.id);
      await _replace(a.copyWith(enabled: false, nextFireAt: () => null));
    }
    await _save();
    notifyListeners();
  }

  Future<void> deleteAlarm(int id) async {
    final a = _require(id);
    await engine.cancel(a.id);
    data.alarms.removeWhere((x) => x.id == id);
    await _save();
    notifyListeners();
  }

  /// Разовый будильник через [after] — для проверки, что всё звонит.
  Future<AlarmDef> testAlarm({Duration after = const Duration(seconds: 15)}) async {
    _requireFunds();
    final at = now.add(after);
    final a = AlarmDef(
      id: data.nextAlarmId,
      hour: at.hour,
      minute: at.minute,
      label: 'Проверка звонка',
      nextFireAt: at,
    );
    data.alarms.add(a);
    await _schedule(a);
    await _save();
    notifyListeners();
    return a;
  }

  AlarmDef _require(int id) {
    final a = _find(id);
    if (a == null) throw const ActionRefused('Будильник не найден');
    final reason = lockReason(a);
    if (reason != null) throw ActionRefused(reason);
    return a;
  }

  Future<void> _replace(AlarmDef a, {bool schedule = false}) async {
    final i = data.alarms.indexWhere((x) => x.id == a.id);
    if (i < 0) return;
    data.alarms[i] = a;
    if (schedule) await _schedule(a);
  }

  Future<void> _schedule(AlarmDef a) async {
    final at = a.nextFireAt;
    if (!a.enabled || at == null) return;
    try {
      await engine.schedule(
        id: a.id,
        at: at,
        title: a.label.isEmpty ? 'Дорогой сон' : a.label,
        body: 'Встань и отсканируй QR. Или заплати: ${tariff.snooze} ₽ за 10 минут, ${tariff.dismiss} ₽ — выключить.',
      );
    } catch (e) {
      debugPrint('schedule ${a.id} failed: $e');
    }
  }

  AlarmDef? get nextAlarm {
    AlarmDef? best;
    for (final a in data.alarms) {
      if (!a.enabled || a.nextFireAt == null) continue;
      if (best == null || a.nextFireAt!.isBefore(best.nextFireAt!)) best = a;
    }
    return best;
  }

  // ───────────────────────── деньги и настройки ─────────────────────────

  Future<LedgerEntry> topUp(int amount) async {
    if (amount <= 0) throw const ActionRefused('Сумма должна быть больше нуля');
    final e = LedgerEntry(no: data.nextReceiptNo, at: now, kind: EntryKind.topUp, amount: amount);
    data.ledger.add(e);
    await _save();
    notifyListeners();
    return e;
  }

  /// Дороже — сразу. Дешевле — только с ближайшего понедельника.
  Future<void> setTariff(Tariff t) async {
    if (t == data.tariff) {
      data.pendingTariff = null;
      data.pendingTariffFrom = null;
    } else if (t.isCheaperThan(data.tariff)) {
      data.pendingTariff = t;
      data.pendingTariffFrom = nextMonday(now);
    } else {
      data.tariff = t;
      data.pendingTariff = null;
      data.pendingTariffFrom = null;
      for (final a in data.alarms) {
        if (a.enabled && a.nextFireAt != null && a.nextFireAt!.isAfter(now)) await _schedule(a);
      }
    }
    await _save();
    notifyListeners();
  }

  /// Код для онбординга: создаётся один раз и сохраняется, чтобы распечатка не устарела после перезапуска.
  Future<String> ensureQrSecret() async {
    if (data.qrSecret.isEmpty) {
      data.qrSecret = newQrSecret();
      await _save();
    }
    return data.qrSecret;
  }

  /// Вход в приложение — только после того, как распечатанный QR отсканирован.
  Future<void> finishOnboardingWithScan(String raw) async {
    if (!isMyQr(raw)) throw const ActionRefused('Это не твой код. Отсканируй распечатку из приложения.');
    await completeOnboarding();
  }

  /// Без проверки скана: для отладки и тестов. Подарка нет — счёт пополняется отдельно.
  Future<void> completeOnboarding({Tariff tariff = Tariff.soft}) async {
    if (data.onboarded) return;
    if (data.qrSecret.isEmpty) data.qrSecret = newQrSecret();
    data.tariff = tariff;
    data.onboarded = true;
    await _save();
    notifyListeners();
  }

  /// Начать смену кода: новый показывается для печати, старый работает, пока новый не отсканирован.
  Future<String> startQrRegeneration() async {
    data.pendingQrSecret ??= newQrSecret();
    await _save();
    notifyListeners();
    return data.pendingQrSecret!;
  }

  bool isPendingQr(String? raw) => raw != null && data.pendingQrSecret != null && raw.trim() == data.pendingQrSecret;

  /// Новый код отсканирован с распечатки — он становится основным, старый больше не работает.
  Future<void> confirmQrRegeneration(String raw) async {
    if (!isPendingQr(raw)) throw const ActionRefused('Это не новый код. Отсканируй свежую распечатку.');
    data.qrSecret = data.pendingQrSecret!;
    data.pendingQrSecret = null;
    await _save();
    notifyListeners();
  }

  Future<void> cancelQrRegeneration() async {
    if (data.pendingQrSecret == null) return;
    data.pendingQrSecret = null;
    await _save();
    notifyListeners();
  }

  String newQrSecret() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final code = List.generate(20, (_) => alphabet[_random.nextInt(alphabet.length)]).join();
    return 'DOROGOYSON:1:$code';
  }

  bool isMyQr(String? raw) => raw != null && data.qrSecret.isNotEmpty && raw.trim() == data.qrSecret;

  Future<void> setDemoMode(bool on) async {
    data.demoMode = on;
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      await store.write(jsonEncode(data.toJson()));
    } catch (e) {
      debugPrint('state: save failed: $e');
    }
  }
}
