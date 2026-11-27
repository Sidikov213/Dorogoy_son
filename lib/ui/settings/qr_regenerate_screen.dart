import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../state/scope.dart';
import '../kit.dart';
import '../scanner/qr_scan_box.dart';
import '../theme.dart';
import 'qr_card.dart';

/// Смена QR: новый код печатается и сканируется с бумаги. До этого работает старый —
/// чтобы утром не оказаться без кода, который можно отсканировать.
class QrRegenerateScreen extends StatefulWidget {
  const QrRegenerateScreen({super.key});

  @override
  State<QrRegenerateScreen> createState() => _QrRegenerateScreenState();
}

class _QrRegenerateScreenState extends State<QrRegenerateScreen> {
  bool _scanning = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    AppScope.read(context).startQrRegeneration();
  }

  Future<void> _confirm(String raw) async {
    if (_busy) return;
    setState(() => _busy = true);
    final state = AppScope.read(context);
    try {
      await state.confirmQrRegeneration(raw);
      if (!mounted) return;
      toast(context, 'Новый код включён. Старый больше не работает — его можно выбросить.');
      Navigator.of(context).pop();
    } on ActionRefused catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, e.message);
      }
    }
  }

  Future<void> _cancel() async {
    await AppScope.read(context).cancelQrRegeneration();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final pending = state.data.pendingQrSecret;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        body: NightBackdrop(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 14, 22, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      GhostButton(
                        label: _scanning ? '← К коду' : '× Отмена',
                        onTap: _busy ? null : (_scanning ? () => setState(() => _scanning = false) : _cancel),
                      ),
                      const Spacer(),
                      Kicker(_scanning ? 'Шаг 2 из 2' : 'Шаг 1 из 2'),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(_scanning ? 'Отсканируй\nновый код' : 'Новый QR', style: T.display(56)),
                  const SizedBox(height: 10),
                  Text(
                    _scanning
                        ? 'Наведи камеру на свежую распечатку. После этого старый код перестанет работать.'
                        : 'Распечатай и повесь вместо старого. Пока новый не отсканирован, работает старый.',
                    style: T.ui(15, color: C.mist),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: Center(
                      child: pending == null
                          ? const SizedBox.shrink()
                          : _scanning
                          ? _PendingScan(onRaw: _confirm, isValid: state.isPendingQr)
                          : SingleChildScrollView(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 30),
                                child: QrCard(data: pending, size: 180),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (!_scanning && pending != null) ...[
                    Center(
                      child: GhostButton(
                        label: 'Поделиться / распечатать',
                        icon: Icons.ios_share_rounded,
                        color: C.brass,
                        onTap: () => shareQr(context, pending),
                      ),
                    ),
                    const SizedBox(height: 12),
                    BigButton(
                      label: 'Распечатал — проверить',
                      trailing: '→',
                      onTap: () => setState(() => _scanning = true),
                    ),
                  ],
                  if (_scanning && (kDebugMode || kIsWeb))
                    Center(
                      child: GhostButton(
                        label: 'Принять без скана (только в отладке)',
                        color: C.brass,
                        onTap: _busy ? null : () => _confirm(pending!),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingScan extends StatelessWidget {
  const _PendingScan({required this.onRaw, required this.isValid});
  final ValueChanged<String> onRaw;
  final bool Function(String raw) isValid;

  @override
  Widget build(BuildContext context) {
    String? last;
    return QrScanBox(
      isValid: (raw) {
        last = raw;
        return isValid(raw);
      },
      onValid: () => onRaw(last!),
      wrongText: 'Это старый или чужой код',
    );
  }
}
