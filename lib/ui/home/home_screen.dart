import 'package:material_ui/material_ui.dart';

import '../../model/alarm.dart';
import '../../state/app_state.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../settings/settings_screen.dart';
import '../theme.dart';
import 'alarm_editor.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onOpenBalance});
  final VoidCallback onOpenBalance;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final alarms = state.alarms;
    final next = state.nextAlarm;
    return NightBackdrop(
      child: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
              sliver: SliverList.list(
                children: [
                  _Header(onOpenBalance: onOpenBalance),
                  for (final n in state.notices) _MissedCard(notice: n),
                  const SizedBox(height: 34),
                  _Hero(next: next, now: state.now),
                  const SizedBox(height: 40),
                  Row(
                    children: [
                      Expanded(child: Kicker('Будильники · ${alarms.length}')),
                      GhostButton(label: '+ Новый', onTap: () => _addAlarm(context, onOpenBalance)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (alarms.isEmpty)
                    state.alarmsBlockedReason != null ? _FundsGate(onOpenBalance: onOpenBalance) : const _Empty(),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 120),
              sliver: SliverList.separated(
                itemCount: alarms.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, i) => _AlarmCard(alarm: alarms[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onOpenBalance});
  final VoidCallback onOpenBalance;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final b = state.balance;
    return Row(
      children: [
        Text('Дорогой сон', style: T.serif(28, italic: true, weight: FontWeight.w600)),
        const Spacer(),
        Pressable(
          onTap: onOpenBalance,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
            decoration: BoxDecoration(
              color: C.nightRaised,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: C.nightLine),
            ),
            child: Row(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: b < 0 ? C.ember : C.brass, shape: BoxShape.circle),
                  child: Text(
                    '₽',
                    style: T.ui(11, color: C.ink, weight: FontWeight.w800, height: 1),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  F.num(b),
                  style: T.mono(14, color: b < 0 ? C.ember : C.moon, weight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        Pressable(
          key: const Key('open-settings'),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: C.nightLine),
            ),
            child: const Icon(Icons.more_horiz_rounded, color: C.moon, size: 20),
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.next, required this.now});
  final AlarmDef? next;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tariff;
    final at = next?.nextFireAt;
    final width = MediaQuery.sizeOf(context).width;
    final size = (width * 0.36).clamp(96.0, 150.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Kicker('Следующий подъём', dot: C.ember),
        const SizedBox(height: 12),
        if (at == null) ...[
          Text('—:—', style: T.display(size, color: C.mistDeep)),
          const SizedBox(height: 12),
          Text('Будильников нет. Сон пока бесплатный.', style: T.ui(16, color: C.mist)),
        ] else ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: BigTime(hour: at.hour, minute: at.minute, size: size),
          ),
          const SizedBox(height: 24),
          Text('${F.until(now, at)} · ${F.dayMonth(at)}', style: T.ui(16, color: C.mist)),
        ],
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Tag('${t.title} · ${t.snooze} / ${t.dismiss} ₽'),
            if (state.data.pendingTariff != null)
              Tag('с пн — ${state.data.pendingTariff!.title.toLowerCase()}', color: C.mist),
          ],
        ),
      ],
    );
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({required this.alarm});
  final AlarmDef alarm;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final a = alarm;
    final on = a.enabled;
    final locked = state.lockReason(a);
    return Pressable(
      scale: 0.985,
      onTap: () => locked != null ? toast(context, locked) : showAlarmEditor(context, alarm: a),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        decoration: BoxDecoration(
          color: on ? C.nightRaised : C.night,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: a.inSession ? C.ember.withValues(alpha: 0.6) : C.nightLine),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  BigTime(
                    hour: a.hour,
                    minute: a.minute,
                    size: 54,
                    color: on ? C.moon : C.mistDeep,
                    colonColor: on ? C.brass : C.mistDeep,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (a.isRepeating)
                        DayLetters(days: a.days, dim: !on)
                      else
                        Text(
                          'Один раз',
                          style: T.ui(12, color: C.mist, weight: FontWeight.w700),
                        ),
                      if (a.label.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '· ${a.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: T.ui(13, color: C.mist),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (a.inSession && a.nextFireAt != null) ...[
                    const SizedBox(height: 10),
                    Tag('Отложен до ${F.time(a.nextFireAt!)} · ×${a.snoozeCount}'),
                  ],
                ],
              ),
            ),
            PillSwitch(
              value: on,
              onChanged: (v) async {
                if (locked != null) return toast(context, locked);
                try {
                  await state.setEnabled(a.id, v);
                  if (v && context.mounted) {
                    final at = state.alarm(a.id)?.nextFireAt;
                    if (at != null) toast(context, 'Зазвонит ${F.until(state.now, at)}');
                  }
                } on ActionRefused catch (e) {
                  if (context.mounted) toast(context, e.message);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _MissedCard extends StatelessWidget {
  const _MissedCard({required this.notice});
  final MissedNotice notice;

  @override
  Widget build(BuildContext context) {
    final e = notice.entry;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: C.ember.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: C.ember.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'Будильник ${F.hm(notice.alarm.hour, notice.alarm.minute)} не подтверждён. ',
                    style: T.ui(14, weight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: 'Считается как «выключил»: списано ${F.rub(e.amount)}.',
                    style: T.ui(14, color: C.mist),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            onPressed: () => AppScope.read(context).dismissNotice(notice),
            icon: const Icon(Icons.close_rounded, color: C.mist, size: 20),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () => showAlarmEditor(context),
      child: Container(
        height: 130,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: C.nightLine, width: 1.2),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Поставь первый', style: T.serif(30, italic: true)),
            const SizedBox(height: 4),
            Text('и посмотрим, сколько стоит твой сон', style: T.ui(14, color: C.mist)),
          ],
        ),
      ),
    );
  }
}

/// Новый будильник — только когда на счёте есть деньги; иначе ведём пополнять.
void _addAlarm(BuildContext context, VoidCallback onOpenBalance) {
  final reason = AppScope.read(context).alarmsBlockedReason;
  if (reason != null) {
    toast(context, reason);
    onOpenBalance();
    return;
  }
  showAlarmEditor(context);
}

/// Пока счёт не пополнен, будильник не поставить: штрафу не с чего списаться.
class _FundsGate extends StatelessWidget {
  const _FundsGate({required this.onOpenBalance});
  final VoidCallback onOpenBalance;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final debt = state.balance < 0;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 22),
      decoration: BoxDecoration(
        color: C.nightRaised,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: C.brass.withValues(alpha: 0.55), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Kicker('Шаг 1 из 2', dot: C.brass),
          const SizedBox(height: 12),
          Text(
            debt ? 'Сначала закрой долг' : 'Сначала пополни счёт',
            style: T.serif(34, italic: true, weight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Штрафы за «ещё 10 минут» и «выключить» списываются с баланса. '
            'Пока на счету нет денег, будильник не поставить.',
            style: T.ui(15, color: C.mist),
          ),
          const SizedBox(height: 18),
          BigButton(label: 'Пополнить счёт', trailing: '→', background: C.brass, onTap: onOpenBalance),
        ],
      ),
    );
  }
}
