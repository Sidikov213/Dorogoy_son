import 'package:material_ui/material_ui.dart';

import '../../model/tariff.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../theme.dart';
import '../../state/app_state.dart';
import 'qr_card.dart';
import 'qr_regenerate_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tariff;
    return Scaffold(
      body: NightBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 40),
            children: [
              Row(
                children: [
                  GhostButton(label: '← Назад', onTap: () => Navigator.of(context).pop()),
                  const Spacer(),
                  const Kicker('Настройки'),
                ],
              ),
              const SizedBox(height: 26),
              Text('Твой QR', style: T.display(56)),
              const SizedBox(height: 10),
              Text(
                'Подъём засчитывается только по этому коду. Распечатай и повесь там, куда утром придётся дойти: в ванной или на кухне.',
                style: T.ui(15, color: C.mist),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: QrCard(data: state.data.qrSecret),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: [
                  GhostButton(
                    label: 'Поделиться / распечатать',
                    icon: Icons.ios_share_rounded,
                    color: C.brass,
                    onTap: () => shareQr(context, state.data.qrSecret),
                  ),
                  GhostButton(label: 'Новый код', icon: Icons.refresh_rounded, onTap: () => _confirmNewQr(context)),
                ],
              ),
              const SizedBox(height: 40),
              const Kicker('Проверка'),
              const SizedBox(height: 12),
              _Row(
                title: 'Позвонить через 15 секунд',
                subtitle: 'Разовый будильник, чтобы проверить звук и экран. Штрафы — как у настоящего.',
                trailing: const Icon(Icons.alarm_rounded, color: C.brass),
                onTap: () async {
                  try {
                    await state.testAlarm();
                    if (context.mounted) toast(context, 'Зазвонит через 15 секунд. Можно заблокировать экран.');
                  } on ActionRefused catch (e) {
                    if (context.mounted) toast(context, e.message);
                  }
                },
              ),
              _Row(
                title: 'Разрешения',
                subtitle: 'Уведомления и точные будильники — без них телефон может не разбудить.',
                trailing: const Icon(Icons.verified_user_outlined, color: C.brass),
                onTap: () async {
                  final missing = await state.engine.ensurePermissions();
                  if (!context.mounted) return;
                  toast(context, missing.isEmpty ? 'Всё разрешено' : 'Не разрешено: ${missing.join(', ')}');
                },
              ),
              _Row(
                title: 'Демо-режим',
                subtitle: 'Подтверждать подъём без QR и шагов. Для показа и эмулятора.',
                trailing: PillSwitch(value: state.data.demoMode, onChanged: state.setDemoMode),
              ),
              const SizedBox(height: 32),
              const Kicker('Правила'),
              const SizedBox(height: 12),
              Text(
                'Встал и отсканировал QR, прошёл $stepsRequired шагов — бесплатно.\n'
                'Ещё $snoozeMinutes минут — ${F.rub(t.snooze)}. Выключить совсем — ${F.rub(t.dismiss)}.\n'
                'Не подтвердил подъём за ${missedAfter.inMinutes} минут (выключил телефон, закрыл приложение) — как «выключить».\n'
                'Штрафы не возвращаются. 70% после комиссии магазина — приюту для животных, 30% — на работу сервиса.\n'
                'Монеты в прототипе ненастоящие.',
                style: T.ui(14, color: C.mist, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmNewQr(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Сделать новый код?', style: T.serif(28, italic: true, weight: FontWeight.w600)),
        content: Text(
          'Нужно, если код сфотографирован на телефон и сканируется не вставая. '
          'Распечатаешь новый и отсканируешь его — тогда старый перестанет работать.',
          style: T.ui(14, color: C.mist),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Отмена',
              style: T.ui(14, color: C.mist, weight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Сделать',
              style: T.ui(14, color: C.ember, weight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const QrRegenerateScreen()));
    }
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.subtitle, required this.trailing, this.onTap});
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      decoration: BoxDecoration(
        color: C.nightRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.nightLine),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.ui(16, weight: FontWeight.w700)),
                const SizedBox(height: 3),
                Text(subtitle, style: T.ui(13, color: C.mist)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
    return onTap == null ? body : Pressable(scale: 0.985, onTap: onTap, child: body);
  }
}
