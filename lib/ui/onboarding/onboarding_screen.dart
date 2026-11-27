import 'package:material_ui/material_ui.dart';

import '../../model/tariff.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../receipt.dart';
import '../settings/qr_card.dart';
import '../stamp.dart';
import '../theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.initialPage = 0});
  final int initialPage;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late final _pages = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    // QR нужен уже на третьем экране — генерируем заранее.
    final s = AppScope.read(context);
    if (s.data.qrSecret.isEmpty) s.data.qrSecret = s.newQrSecret();
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < 2) {
      _pages.nextPage(duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    } else {
      _start();
    }
  }

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    final s = AppScope.read(context);
    await s.completeOnboarding();
    final missing = await s.engine.ensurePermissions();
    if (mounted && missing.isNotEmpty) {
      toast(context, 'Без разрешения на ${missing.join(' и ')} будильник может промолчать. Включи в настройках.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      body: NightBackdrop(
        glow: const Alignment(0.3, -0.5),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
                child: Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          height: 3,
                          margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: i <= _page ? C.brass : C.nightLine,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (p) => setState(() => _page = p),
                  children: [
                    const _Intro(),
                    const _Rules(),
                    _QrPage(secret: state.data.qrSecret),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: BigButton(
                  label: switch (_page) {
                    0 => 'Как это работает',
                    1 => 'Понятно',
                    _ => 'Начать',
                  },
                  trailing: _page == 2 ? '+${F.rub(welcomeGift)}' : '→',
                  onTap: _starting ? null : _next,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return FitOrScroll(
      padding: const EdgeInsets.fromLTRB(22, 0, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          Align(
            alignment: Alignment.centerRight,
            child: RotatingStamp(
              text: 'ДОРОГОЙ СОН · ДОРОГОЙ СОН · ',
              size: 128,
              color: C.brass,
              center: Text('₽', style: T.display(44, color: C.ember)),
            ),
          ),
          const SizedBox(height: 18),
          Text('Сон —\nэто\nдорого.', style: T.display(96)),
          const SizedBox(height: 22),
          Text(
            'Будильник, в котором поспать ещё стоит денег. Встал — бесплатно. Отложил — заплатил.',
            style: T.ui(17, color: C.mist),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 40, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Правила\nутра', style: T.display(72)),
          const SizedBox(height: 26),
          Receipt(
            children: [
              Text(
                'ПРАЙС-ЛИСТ',
                textAlign: TextAlign.center,
                style: T.mono(13, weight: FontWeight.w600),
              ),
              const ReceiptRule(),
              ReceiptLine('Встал, QR и $stepsRequired шагов', '0 ₽', bold: true),
              ReceiptLine('Ещё $snoozeMinutes минут', 'от ${Tariff.soft.snooze} ₽'),
              ReceiptLine('Выключить совсем', 'от ${Tariff.soft.dismiss} ₽'),
              ReceiptLine('Не подтвердил за ${missedAfter.inMinutes} мин', 'как выключил'),
              const ReceiptRule(),
              Text(
                'Штрафы не возвращаются.\n70% — приюту для животных.',
                textAlign: TextAlign.center,
                style: T.mono(11, color: C.inkSoft),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Цену можно поднять в любой момент: «Серьёзный» — ${Tariff.serious.snooze} / ${Tariff.serious.dismiss} ₽, '
            '«Жёсткий» — ${Tariff.hard.snooze} / ${Tariff.hard.dismiss} ₽.',
            style: T.ui(15, color: C.mist),
          ),
        ],
      ),
    );
  }
}

class _QrPage extends StatelessWidget {
  const _QrPage({required this.secret});
  final String secret;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 40, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Твой\nличный QR', style: T.display(72)),
          const SizedBox(height: 14),
          Text(
            'Распечатай и повесь в ванной. Утром дойди до него и отсканируй — только так подъём бесплатный.',
            style: T.ui(15, color: C.mist),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 30),
            child: QrCard(data: secret, size: 170),
          ),
          const SizedBox(height: 16),
          Center(
            child: GhostButton(
              label: 'Поделиться / распечатать',
              icon: Icons.ios_share_rounded,
              color: C.brass,
              onTap: () => shareQr(context, secret),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text('Код можно открыть позже в настройках.', style: T.ui(13, color: C.mistDeep)),
          ),
        ],
      ),
    );
  }
}
