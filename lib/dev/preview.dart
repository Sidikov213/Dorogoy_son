import 'package:material_ui/material_ui.dart';

import '../app.dart';
import '../model/alarm.dart';
import '../model/app_data.dart';
import '../model/morning.dart';
import '../model/tariff.dart';
import '../services/alarm_engine_web.dart';
import '../services/store.dart';
import '../state/app_state.dart';
import '../ui/morning/morning_flow.dart';

/// Сцены для веб-превью дизайна: `?preview=home`. Данные выдуманные, часы заморожены.
Future<Widget> buildPreview(String scene) async {
  final evening = DateTime(2026, 11, 27, 22, 47);
  final morning = DateTime(2026, 11, 28, 7, 30, 4);
  final atMorning = {'ring', 'scan', 'steps', 'woke', 'paid', 'paid-dismiss', 'low'}.contains(scene);
  final now = atMorning ? morning : evening;

  final data = AppData(
    onboarded: !scene.startsWith('onboarding'),
    qrSecret: 'DOROGOYSON:1:K7Q2M9XW4TPR8ZB3HN6V',
    tariff: Tariff.soft,
    alarms: [
      AlarmDef(
        id: 1,
        hour: 7,
        minute: 30,
        days: const {1, 2, 3, 4, 5, 6, 7},
        label: atMorning ? '' : 'Подъём',
        nextFireAt: atMorning ? DateTime(2026, 11, 28, 7, 30) : DateTime(2026, 11, 28, 7, 30),
        snoozeCount: scene == 'ring' ? 1 : 0,
        sessionStartedAt: scene == 'ring' ? DateTime(2026, 11, 28, 7, 20) : null,
      ),
      AlarmDef(
        id: 2,
        hour: 6,
        minute: 45,
        days: const {1, 3, 5},
        label: 'Зал',
        nextFireAt: DateTime(2026, 11, 30, 6, 45),
      ),
      const AlarmDef(id: 3, hour: 9, minute: 0, days: {6, 7}, enabled: false),
    ],
    ledger: _history(),
  );
  if (scene == 'home-locked') {
    // Только что прошёл онбординг: счёт не пополнен, будильников нет.
    data.alarms.clear();
    data.ledger.clear();
  }
  if (scene == 'low') {
    data.tariff = Tariff.hard;
  }
  if (scene == 'missed') {
    data.alarms[0] = data.alarms[0].copyWith(nextFireAt: () => DateTime(2026, 11, 27, 22, 10));
  }

  final store = MemoryStore();
  await store.write('');
  final state = AppState(engine: MemoryAlarmEngine(), store: store, clock: () => now);
  state.data = data;
  await state.load(); // пустое хранилище — данные остаются из сида
  state.data = data;
  await state.reconcile();

  LedgerEntry? result;
  if (scene == 'woke') {
    result = LedgerEntry(no: 43, at: now, kind: EntryKind.morning, amount: 0, action: MorningAction.woke);
  } else if (scene == 'paid' || scene == 'paid-dismiss') {
    final snooze = scene == 'paid';
    final amount = snooze ? Tariff.soft.snooze : Tariff.soft.dismiss;
    result = LedgerEntry(
      no: 43,
      at: now,
      kind: EntryKind.morning,
      amount: amount,
      action: snooze ? MorningAction.snoozed : MorningAction.dismissed,
    );
    data.ledger.add(result);
    if (snooze) {
      data.alarms[0] = data.alarms[0].copyWith(nextFireAt: () => DateTime(2026, 11, 28, 7, 40), snoozeCount: 1);
    }
  }

  final step = switch (scene) {
    'ring' || 'low' => MorningStep.ring,
    'scan' => MorningStep.scan,
    'steps' => MorningStep.steps,
    'woke' || 'paid' || 'paid-dismiss' => MorningStep.result,
    _ => null,
  };
  return DorogoySonApp(
    state: state,
    startAt: StartAt(
      tab: switch (scene) {
        'balance' => 1,
        'summary' => 2,
        _ => 0,
      },
      onboardingPage: switch (scene) {
        'onboarding2' => 1,
        'onboarding3' => 2,
        'onboarding4' => 3,
        _ => 0,
      },
      morningStep: step,
      morningResult: result,
      openEditor: scene == 'editor',
      openSettings: scene == 'settings',
    ),
  );
}

List<LedgerEntry> _history() {
  var no = 0;
  final out = <LedgerEntry>[
    LedgerEntry(no: ++no, at: DateTime(2026, 11, 2, 21, 4), kind: EntryKind.topUp, amount: 300),
  ];
  // Ноябрь: в основном честные утра, но не всегда.
  const plan = <int, List<MorningAction>>{
    3: [MorningAction.woke],
    4: [MorningAction.snoozed, MorningAction.woke],
    5: [MorningAction.woke],
    6: [MorningAction.woke],
    7: [MorningAction.dismissed],
    10: [MorningAction.woke],
    11: [MorningAction.snoozed, MorningAction.snoozed, MorningAction.woke],
    12: [MorningAction.woke],
    13: [MorningAction.woke],
    14: [MorningAction.missed],
    15: [MorningAction.snoozed, MorningAction.dismissed],
    17: [MorningAction.woke],
    18: [MorningAction.woke],
    19: [MorningAction.snoozed, MorningAction.woke],
    20: [MorningAction.woke],
    21: [MorningAction.dismissed],
    24: [MorningAction.woke],
    25: [MorningAction.woke],
    26: [MorningAction.woke],
    27: [MorningAction.woke],
  };
  plan.forEach((day, actions) {
    var t = DateTime(2026, 11, day, 7, 30);
    for (final a in actions) {
      final amount = switch (a) {
        MorningAction.woke => 0,
        MorningAction.snoozed => Tariff.soft.snooze,
        MorningAction.dismissed || MorningAction.missed => Tariff.soft.dismiss,
      };
      out.add(LedgerEntry(no: ++no, at: t, kind: EntryKind.morning, amount: amount, action: a));
      t = t.add(const Duration(minutes: 10));
    }
    if (day == 10) {
      out.add(LedgerEntry(no: ++no, at: DateTime(2026, 11, 10, 20, 15), kind: EntryKind.topUp, amount: 300));
    }
  });
  return out;
}
