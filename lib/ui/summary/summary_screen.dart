import 'package:material_ui/material_ui.dart';

import '../../model/money.dart';
import '../../model/morning.dart';
import '../../model/summary.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../receipt.dart';
import '../theme.dart';

class SummaryScreen extends StatefulWidget {
  const SummaryScreen({super.key});

  @override
  State<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends State<SummaryScreen> {
  int _offset = 0; // 0 — текущий месяц, −1 — прошлый

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = state.now;
    final m = DateTime(now.year, now.month + _offset);
    final s = MonthSummary.of(state.data.ledger, m.year, m.month);
    final streak = cleanStreak(state.data.ledger);
    final isCurrent = _offset == 0;
    return NightBackdrop(
      glow: const Alignment(0.8, -0.6),
      glowColor: C.ember,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 120),
          children: [
            Row(
              children: [
                Text('Итоги', style: T.serif(28, italic: true, weight: FontWeight.w600)),
                const Spacer(),
                _Arrow(icon: Icons.chevron_left_rounded, onTap: () => setState(() => _offset--)),
                SizedBox(
                  width: 120,
                  child: Text(
                    '${F.monthName(m.month)}${m.year == now.year ? '' : ' ${m.year}'}',
                    textAlign: TextAlign.center,
                    style: T.ui(15, weight: FontWeight.w700),
                  ),
                ),
                _Arrow(icon: Icons.chevron_right_rounded, onTap: isCurrent ? null : () => setState(() => _offset++)),
              ],
            ),
            const SizedBox(height: 34),
            Kicker(isCurrent ? 'В этом месяце ты проспал на' : 'В ${F.monthPrep(m.month)} ты проспал на', dot: C.ember),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: F.num(s.paid)),
                    TextSpan(
                      text: ' ₽',
                      style: T.display(80, color: C.moon),
                    ),
                  ],
                ),
                style: T.display(124, color: s.paid > 0 ? C.ember : C.moon),
              ),
            ),
            const SizedBox(height: 26),
            Text(_verdict(s), style: T.ui(16, color: C.mist)),
            const SizedBox(height: 28),
            _Calendar(year: m.year, month: m.month, marks: s.marks, today: isCurrent ? now.day : null),
            const SizedBox(height: 14),
            const _Legend(),
            const SizedBox(height: 28),
            _ShelterCard(summary: s),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _Stat(value: '${s.cleanMornings}', label: 'честных\nутр', color: C.moon),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stat(value: '${s.count(MorningAction.snoozed)}', label: 'раз\nотложил', color: C.brass),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stat(
                    value: '${s.count(MorningAction.dismissed) + s.count(MorningAction.missed)}',
                    label: 'раз\nсдался',
                    color: C.ember,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _Stat(value: '$streak', label: 'честных утр подряд — текущая серия', color: C.moon, wide: true),
            const SizedBox(height: 28),
            Kicker('Счёт за ${F.monthName(m.month).toLowerCase()}'),
            const SizedBox(height: 12),
            Receipt(
              children: [
                ReceiptLine('Подъёмов', '${s.mornings}'),
                ReceiptLine('Отложил', '× ${s.count(MorningAction.snoozed)}'),
                ReceiptLine('Выключил', '× ${s.count(MorningAction.dismissed)}'),
                ReceiptLine('Не подтвердил', '× ${s.count(MorningAction.missed)}'),
                const ReceiptRule(),
                ReceiptLine('Приюту, 70%', F.rub(s.shelter)),
                ReceiptLine('Сервису, 30%', F.rub(s.service)),
                ReceiptLine('Комиссия магазина', F.rub(s.store)),
                const ReceiptRule(),
                ReceiptLine('ИТОГО', F.rub(s.paid), bold: true, size: 15),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _verdict(MonthSummary s) {
    if (s.isEmpty) return 'Утр с будильником пока не было.';
    if (s.paid == 0) return 'Ни рубля. Железная дисциплина.';
    final share = s.cleanMornings / s.mornings;
    if (share >= 0.8) return 'Почти идеально. Почти.';
    if (share >= 0.5) return 'Половина утр — честные. Вторая половина — дорогие.';
    return 'Сон этого месяца вышел дорогим.';
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    child: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: C.nightLine),
      ),
      child: Icon(icon, color: C.moon, size: 20),
    ),
  );
}

class _Calendar extends StatelessWidget {
  const _Calendar({required this.year, required this.month, required this.marks, this.today});
  final int year;
  final int month;
  final Map<int, DayMark> marks;
  final int? today;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(year, month);
    final days = DateTime(year, month + 1, 0).day;
    final lead = first.weekday - 1;
    final cells = lead + days;
    final rows = (cells / 7).ceil();
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        color: C.nightRaised,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: C.nightLine),
      ),
      child: Column(
        children: [
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: Text(
                    F.weekLetters[i],
                    textAlign: TextAlign.center,
                    style: T.ui(11, color: C.mistDeep, weight: FontWeight.w800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (var r = 0; r < rows; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: Builder(
                        builder: (_) {
                          final day = r * 7 + c - lead + 1;
                          if (day < 1 || day > days) return const SizedBox(height: 38);
                          return _DayCell(day: day, mark: marks[day], today: day == today);
                        },
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, this.mark, this.today = false});
  final int day;
  final DayMark? mark;
  final bool today;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg) = switch (mark) {
      DayMark.clean => (C.paper, C.paper, C.ink),
      DayMark.snoozed => (Colors.transparent, C.ember, C.ember),
      DayMark.gaveUp => (C.ember, C.ember, C.ink),
      null => (Colors.transparent, today ? C.mist : Colors.transparent, C.mistDeep),
    };
    return Center(
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: border, width: 1.4),
        ),
        child: Text(
          '$day',
          style: T.mono(12, color: fg, weight: mark == null ? FontWeight.w400 : FontWeight.w600),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget item(Color bg, Color border, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: Border.all(color: border, width: 1.4),
          ),
        ),
        const SizedBox(width: 6),
        Text(text, style: T.ui(12, color: C.mist)),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        item(C.paper, C.paper, 'встал'),
        item(Colors.transparent, C.ember, 'отложил'),
        item(C.ember, C.ember, 'выключил или проспал'),
      ],
    );
  }
}

class _ShelterCard extends StatelessWidget {
  const _ShelterCard({required this.summary});
  final MonthSummary summary;

  @override
  Widget build(BuildContext context) {
    final s = summary;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [C.brass, C.brassDeep],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -6,
            top: -10,
            child: Text('♥', style: T.display(96, color: C.ink.withValues(alpha: 0.08))),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Kicker('Приюту для животных', color: C.ink.withValues(alpha: 0.7)),
              const SizedBox(height: 8),
              Text(F.rub(s.shelter), style: T.display(64, color: C.ink)),
              const SizedBox(height: 6),
              Text(
                s.shelter == 0
                    ? 'Пока ничего — и это хорошая новость.'
                    : '≈ ${F.decimal(s.feedKg)} кг корма (по ${F.rub(feedRubPerKg)} за кг).',
                style: T.ui(15, color: C.ink, weight: FontWeight.w600),
              ),
              const SizedBox(height: 10),
              Text(
                '70% каждого штрафа после комиссии магазина. Приют-партнёр появится к запуску.',
                style: T.ui(12, color: C.ink.withValues(alpha: 0.7)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.color, this.wide = false});
  final String value;
  final String label;
  final Color color;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: C.nightRaised,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: C.nightLine),
      ),
      child: wide
          ? Row(
              children: [
                Text(value, style: T.display(48, color: color)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(label, style: T.ui(13, color: C.mist)),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: T.display(48, color: color)),
                const SizedBox(height: 4),
                Text(label, style: T.ui(12, color: C.mist, height: 1.25)),
              ],
            ),
    );
  }
}
