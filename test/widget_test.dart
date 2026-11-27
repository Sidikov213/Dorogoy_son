import 'package:dorogoy_son/app.dart';
import 'package:dorogoy_son/model/morning.dart';
import 'package:dorogoy_son/model/tariff.dart';
import 'package:dorogoy_son/services/alarm_engine_web.dart';
import 'package:dorogoy_son/services/store.dart';
import 'package:dorogoy_son/state/app_state.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Clock {
  DateTime t = DateTime(2026, 11, 27, 22, 0);
  DateTime call() => t;
}

Future<(AppState, MemoryAlarmEngine, _Clock)> _boot(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
  final clock = _Clock();
  final engine = MemoryAlarmEngine();
  final state = AppState(engine: engine, store: MemoryStore(), clock: clock.call);
  await tester.pumpWidget(DorogoySonApp(state: state));
  await state.load();
  await tester.pumpAndSettle();
  return (state, engine, clock);
}

Future<void> _teardown(WidgetTester tester, AppState state) async {
  await tester.pumpWidget(const SizedBox());
  state.dispose();
  (state.engine as MemoryAlarmEngine).dispose();
  await tester.binding.setSurfaceSize(null);
  tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
}

/// Дотянуть слайдер оплаты до конца.
Future<void> _slide(WidgetTester tester, String label) async {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
  final knob = find.descendant(
    of: find.ancestor(of: row, matching: find.byType(Stack)).first,
    matching: find.text('→'),
  );
  await tester.drag(knob, const Offset(400, 0));
  await tester.pumpAndSettle();
}

/// Настоящие шрифты приложения, чтобы разметка в тестах совпадала с телефоном.
Future<void> _loadFonts() async {
  const families = {
    'Cormorant': [
      'CormorantGaramond-Medium',
      'CormorantGaramond-SemiBold',
      'CormorantGaramond-MediumItalic',
      'CormorantGaramond-SemiBoldItalic',
    ],
    'JetBrainsMono': ['JetBrainsMono-Regular', 'JetBrainsMono-SemiBold'],
    'Manrope': ['Manrope-Regular', 'Manrope-Medium', 'Manrope-SemiBold', 'Manrope-Bold', 'Manrope-ExtraBold'],
  };
  for (final e in families.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);
  testWidgets('онбординг: без скана распечатки не пускает, потом — «сначала пополни счёт»', (tester) async {
    final (state, _, _) = await _boot(tester);
    expect(find.textContaining('дорого'), findsOneWidget);
    await tester.tap(find.text('Как это работает'));
    await tester.pumpAndSettle();
    expect(find.text('ПРАЙС-ЛИСТ'), findsOneWidget);
    await tester.tap(find.text('Понятно'));
    await tester.pumpAndSettle();
    expect(state.data.qrSecret, isNotEmpty);
    await tester.tap(find.text('Распечатал — проверить'));
    await tester.pumpAndSettle();
    // Шаг скана: дальше без него не пройти (кнопок «Начать» больше нет).
    expect(find.text('Отсканируй\nраспечатку'), findsOneWidget);
    expect(state.data.onboarded, isFalse);
    expect(find.text('Начать'), findsNothing);
    // Назад к коду и снова вперёд.
    await tester.tap(find.text('← К коду'));
    await tester.pumpAndSettle();
    expect(find.text('Распечатал — проверить'), findsOneWidget);
    await tester.tap(find.text('Распечатал — проверить'));
    await tester.pumpAndSettle();
    // В тестах (debug) есть пропуск вместо камеры.
    await tester.tap(find.text('Пропустить (только в отладке)'));
    await tester.pumpAndSettle();
    expect(state.data.onboarded, isTrue);
    expect(state.balance, 0, reason: 'подарка больше нет');
    expect(find.text('Сначала пополни счёт'), findsOneWidget);
    // «+ Новый» без денег ведёт в «Счёт».
    await tester.tap(find.text('+ Новый'));
    await tester.pumpAndSettle();
    expect(find.text('УРОВЕНЬ БОЛИ'), findsOneWidget);
    expect(state.alarms, isEmpty);
    await _teardown(tester, state);
  });

  testWidgets('после пополнения плашка исчезает и будильник ставится', (tester) async {
    final (state, engine, _) = await _boot(tester);
    await state.completeOnboarding();
    await tester.pumpAndSettle();
    expect(find.text('Сначала пополни счёт'), findsOneWidget);
    await tester.tap(find.text('Пополнить счёт'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('100').first);
    await tester.pumpAndSettle();
    expect(state.balance, 100);
    await tester.tap(find.text('Будильники').last);
    await tester.pumpAndSettle();
    expect(find.text('Сначала пополни счёт'), findsNothing);
    await tester.tap(find.text('+ Новый'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Поставить'));
    await tester.pumpAndSettle();
    expect(state.alarms, hasLength(1));
    expect(engine.scheduled, hasLength(1));
    await _teardown(tester, state);
  });

  testWidgets('поставить будильник через редактор', (tester) async {
    final (state, engine, _) = await _boot(tester);
    await state.completeOnboarding();
    await state.topUp(300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ Новый'));
    await tester.pumpAndSettle();
    expect(find.text('НОВЫЙ БУДИЛЬНИК'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Зал');
    await tester.tap(find.text('Поставить'));
    await tester.pumpAndSettle();
    expect(state.alarms, hasLength(1));
    expect(state.alarms.single.label, 'Зал');
    expect(engine.scheduled, hasLength(1));
    expect(find.textContaining('Зал'), findsWidgets);
    await _teardown(tester, state);
  });

  testWidgets('звонок → «Ещё 10 минут» → чек → снова звонок → «Выключить»', (tester) async {
    final (state, engine, clock) = await _boot(tester);
    await state.completeOnboarding();
    await state.topUp(300);
    final a = await state.addAlarm(hour: 7, minute: 30, days: {1, 2, 3, 4, 5, 6, 7});
    clock.t = DateTime(2026, 11, 28, 7, 30, 1);
    engine.ring(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('ДОРОГОЙ СОН ЗВОНИТ'), findsOneWidget);

    await _slide(tester, 'Ещё 10 минут');
    expect(find.text('кассовый чек сна'), findsOneWidget);
    expect(find.textContaining('Разбужу в 07:40'), findsOneWidget);
    expect(state.balance, 300 - Tariff.soft.snooze);
    await tester.tap(find.text('Спать дальше'));
    await tester.pumpAndSettle();
    expect(find.text('ДОРОГОЙ СОН ЗВОНИТ'), findsNothing);
    expect(find.textContaining('Отложен до 07:40'), findsOneWidget);

    clock.t = DateTime(2026, 11, 28, 7, 40, 1);
    engine.ring(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Уже отложено'), findsOneWidget);
    await _slide(tester, 'Выключить совсем');
    expect(find.text('Будильник выключен.'), findsOneWidget);
    expect(state.balance, 300 - Tariff.soft.snooze - Tariff.soft.dismiss);
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(state.data.ledger.where((e) => e.kind == EntryKind.morning), hasLength(2));
    await _teardown(tester, state);
  });

  testWidgets('честный подъём в демо-режиме: QR и шаги → «Доброе утро»', (tester) async {
    final (state, engine, clock) = await _boot(tester);
    await state.completeOnboarding();
    await state.topUp(300);
    await state.setDemoMode(true);
    final a = await state.addAlarm(hour: 7, minute: 0);
    clock.t = DateTime(2026, 11, 28, 7, 0, 5);
    engine.ring(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Я встал'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('QR-код'), findsWidgets);
    await tester.tap(find.text('Пропустить (демо-режим)'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('шагов'), findsWidgets);
    await tester.tap(find.text('Засчитать шаги (демо-режим)'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Доброе'), findsOneWidget);
    expect(state.balance, 300);
    expect(state.data.ledger.last.action, MorningAction.woke);
    await tester.tap(find.text('Начать день'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Доброе'), findsNothing);
    await _teardown(tester, state);
  });

  testWidgets('не хватает денег — платные кнопки выключены', (tester) async {
    final (state, engine, clock) = await _boot(tester);
    await state.completeOnboarding();
    await state.topUp(300);
    await state.setTariff(Tariff.hard);
    final a = await state.addAlarm(hour: 7, minute: 0);
    clock.t = DateTime(2026, 11, 28, 7, 0, 5);
    engine.ring(a.id);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // 300 ₽ подарка хватает только на «отложить» за 300 ₽, «выключить» за 500 ₽ — нет.
    expect(find.textContaining('Не хватает'), findsOneWidget);
    expect(find.text('Не хватает 200\u00A0₽'), findsOneWidget);
    await _teardown(tester, state);
  });

  testWidgets('все вкладки и настройки открываются', (tester) async {
    final (state, _, _) = await _boot(tester);
    await state.completeOnboarding();
    await state.topUp(300);
    await state.addAlarm(hour: 6, minute: 45, days: {1, 3, 5}, label: 'Зал');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Счёт').last);
    await tester.pumpAndSettle();
    expect(find.text('УРОВЕНЬ БОЛИ'), findsOneWidget);
    await tester.tap(find.text('Итоги').last);
    await tester.pumpAndSettle();
    expect(find.text('ПРИЮТУ ДЛЯ ЖИВОТНЫХ'), findsOneWidget);
    await tester.tap(find.text('Будильники').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Твой QR'), findsOneWidget);
    await _teardown(tester, state);
  });
}
