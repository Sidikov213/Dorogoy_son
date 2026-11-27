import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../model/tariff.dart';
import '../../state/app_state.dart';
import '../../state/scope.dart';
import '../kit.dart';
import '../receipt.dart';
import '../scanner/qr_scan_box.dart';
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
  late int _page = widget.initialPage.clamp(0, 2);
  late bool _scanning = widget.initialPage >= 3;
  bool _starting = false;

  /// Пропуск скана — только в отладочной сборке и веб-превью (там нет камеры).
  static bool get _canSkipScan => kDebugMode || kIsWeb;

  @override
  void initState() {
    super.initState();
    // QR нужен уже на третьем экране — создаём и сохраняем заранее, чтобы распечатка не устарела.
    AppScope.read(context).ensureQrSecret();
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
      setState(() => _scanning = true);
    }
  }

  /// Распечатка отсканирована (или пропуск в отладке) — входим в приложение.
  Future<void> _finish({String? raw}) async {
    if (_starting) return;
    setState(() => _starting = true);
    final s = AppScope.read(context);
    try {
      if (raw != null) {
        await s.finishOnboardingWithScan(raw);
      } else {
        await s.completeOnboarding();
      }
    } on ActionRefused catch (e) {
      if (mounted) {
        setState(() => _starting = false);
        toast(context, e.message);
      }
      return;
    }
    final missing = await s.engine.ensurePermissions();
    if (!mounted) return;
    toast(
      context,
      missing.isEmpty
          ? 'Код принят. Теперь пополни счёт — и можно ставить будильник.'
          : 'Код принят. Без разрешения на ${missing.join(' и ')} будильник может промолчать — включи в настройках.',
    );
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
                    for (var i = 0; i < 4; i++)
                      Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          height: 3,
                          margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                          decoration: BoxDecoration(
                            color: i <= (_scanning ? 3 : _page) ? C.brass : C.nightLine,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _scanning
                    ? _ScanStep(
                        busy: _starting,
                        isValid: state.isMyQr,
                        onValid: (raw) => _finish(raw: raw),
                        onBack: () => setState(() => _scanning = false),
                        onSkip: _canSkipScan ? () => _finish() : null,
                      )
                    : PageView(
                        controller: _pages,
                        onPageChanged: (p) => setState(() => _page = p),
                        children: [
                          const _Intro(),
                          const _Rules(),
                          _QrPage(secret: state.data.qrSecret),
                        ],
                      ),
              ),
              if (!_scanning)
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                  child: BigButton(
                    label: switch (_page) {
                      0 => 'Как это работает',
                      1 => 'Понятно',
                      _ => 'Распечатал — проверить',
                    },
                    trailing: '→',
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
            'Распечатай и повесь в ванной. Утром дойди до него и отсканируй — только так подъём бесплатный. '
            'Дальше пустим, только когда отсканируешь распечатку.',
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
          Text(
            'Нет принтера — отправь картинку на другое устройство и оставь его там, куда утром придётся дойти.',
            textAlign: TextAlign.center,
            style: T.ui(13, color: C.mistDeep),
          ),
        ],
      ),
    );
  }
}

/// Последний шаг: отсканировать распечатанный код. Без этого в приложение не попасть —
/// иначе можно забыть про распечатку и утром платить за то, что нечего сканировать.
class _ScanStep extends StatelessWidget {
  const _ScanStep({
    required this.busy,
    required this.isValid,
    required this.onValid,
    required this.onBack,
    this.onSkip,
  });

  final bool busy;
  final bool Function(String raw) isValid;
  final ValueChanged<String> onValid;
  final VoidCallback onBack;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    String? last;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GhostButton(label: '← К коду', onTap: busy ? null : onBack),
          const SizedBox(height: 22),
          Text('Отсканируй\nраспечатку', style: T.display(60)),
          const SizedBox(height: 12),
          Text(
            'Наведи камеру на бумажный QR. Так мы знаем, что он уже висит на месте и утром тебе будет что сканировать.',
            style: T.ui(15, color: C.mist),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: Center(
              child: QrScanBox(
                isValid: (raw) {
                  last = raw;
                  return isValid(raw);
                },
                onValid: () => onValid(last!),
                wrongText: 'Это не тот код',
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (onSkip != null)
            Center(
              child: GhostButton(label: 'Пропустить (только в отладке)', color: C.brass, onTap: busy ? null : onSkip),
            ),
        ],
      ),
    );
  }
}
