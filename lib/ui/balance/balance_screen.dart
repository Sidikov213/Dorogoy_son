import 'package:material_ui/material_ui.dart';

import '../../model/morning.dart';
import '../../model/tariff.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../receipt.dart';
import '../theme.dart';

class BalanceScreen extends StatelessWidget {
  const BalanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final b = state.balance;
    final history = state.data.ledger.reversed.take(40).toList();
    return NightBackdrop(
      glow: const Alignment(-0.7, -0.8),
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 120),
          children: [
            Text('Счёт', style: T.serif(28, italic: true, weight: FontWeight.w600)),
            const SizedBox(height: 34),
            Kicker(b < 0 ? 'Долг' : 'На счёте', dot: b < 0 ? C.ember : C.brass),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: F.num(b)),
                    TextSpan(
                      text: ' ₽',
                      style: T.display(80, color: b < 0 ? C.ember : C.brass),
                    ),
                  ],
                ),
                style: T.display(124, color: b < 0 ? C.ember : C.moon),
              ),
            ),
            const SizedBox(height: 26),
            Text(
              b < 0
                  ? 'Неподтверждённый подъём увёл счёт в минус. Пополни, чтобы снова можно было откупиться.'
                  : 'Из этих денег списываются штрафы. Монеты пока ненастоящие — это прототип.',
              style: T.ui(15, color: C.mist),
            ),
            const SizedBox(height: 28),
            const Kicker('Пополнить'),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.7,
              children: [for (final p in topUpPacks) _Ticket(amount: p)],
            ),
            const SizedBox(height: 36),
            const Kicker('Уровень боли'),
            const SizedBox(height: 6),
            Text(
              'Дороже — сразу. Дешевле — только с понедельника, чтобы не сбавить цену вечером перед сном.',
              style: T.ui(13, color: C.mist),
            ),
            const SizedBox(height: 14),
            for (final t in Tariff.values) _TariffCard(tariff: t),
            const SizedBox(height: 30),
            const Kicker('История'),
            const SizedBox(height: 12),
            if (history.isEmpty)
              Text('Пока пусто.', style: T.ui(14, color: C.mist))
            else
              Receipt(
                children: [
                  for (final e in history)
                    ReceiptLine(
                      '${F.stamp(e.at)}  ${_title(e)}',
                      F.rub(e.balanceDelta, sign: true),
                      color: e.balanceDelta < 0 ? C.ink : C.inkSoft,
                      size: 12,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static String _title(LedgerEntry e) => switch (e.kind) {
    EntryKind.topUp => 'Пополнение',
    EntryKind.gift => 'Подарок',
    EntryKind.morning => e.action?.title ?? '',
  };
}

class _Ticket extends StatelessWidget {
  const _Ticket({required this.amount});
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: () async {
        final state = AppScope.read(context);
        await state.topUp(amount);
        if (context.mounted) toast(context, 'Зачислено ${F.rub(amount)} (демо). На счёте ${F.rub(state.balance)}');
      },
      child: ClipPath(
        clipper: const _TicketClipper(),
        child: Container(
          color: C.nightRaised,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('+', style: T.display(40, color: C.brass)),
                  Text(F.num(amount), style: T.display(40)),
                  Text(' ₽', style: T.display(28, color: C.brass)),
                ],
              ),
              Text('демо · бесплатно', style: T.mono(11, color: C.mist)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Билет с полукруглыми вырезами по бокам.
class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    const r = 10.0;
    final cy = size.height * 0.62;
    final rect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(20));
    final base = Path()..addRRect(rect);
    final holes = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, cy), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(size.width, cy), radius: r));
    return Path.combine(PathOperation.difference, base, holes);
  }

  @override
  bool shouldReclip(_TicketClipper oldClipper) => false;
}

class _TariffCard extends StatelessWidget {
  const _TariffCard({required this.tariff});
  final Tariff tariff;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final current = state.tariff == tariff;
    final pending = state.data.pendingTariff == tariff;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        scale: 0.985,
        onTap: current && state.data.pendingTariff == null
            ? null
            : () async {
                final cheaper = tariff.isCheaperThan(state.tariff);
                await state.setTariff(tariff);
                if (!context.mounted) return;
                toast(
                  context,
                  current
                      ? 'Остаёмся на «${tariff.title}»'
                      : cheaper
                      ? '«${tariff.title}» включится с понедельника'
                      : 'Теперь «${tariff.title}»: ${tariff.snooze} / ${tariff.dismiss} ₽',
                );
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(20, 16, 18, 16),
          decoration: BoxDecoration(
            color: current ? C.ember.withValues(alpha: 0.1) : C.nightRaised,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: current ? C.ember : C.nightLine, width: current ? 1.4 : 1),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(tariff.title, style: T.serif(30, italic: true, weight: FontWeight.w600)),
                        const SizedBox(width: 10),
                        if (current) const Tag('сейчас', filled: true),
                        if (pending) const Tag('с пн', color: C.brass),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(tariff.note, style: T.ui(13, color: C.mist)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${tariff.snooze} ₽',
                    style: T.mono(15, color: C.moon, weight: FontWeight.w600),
                  ),
                  Text('отложить', style: T.ui(11, color: C.mist)),
                  const SizedBox(height: 6),
                  Text(
                    '${tariff.dismiss} ₽',
                    style: T.mono(15, color: C.ember, weight: FontWeight.w600),
                  ),
                  Text('выключить', style: T.ui(11, color: C.mist)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
