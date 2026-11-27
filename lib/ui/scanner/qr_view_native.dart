import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../theme.dart';

/// Камера, которая ищет QR-коды.
class QrView extends StatefulWidget {
  const QrView({super.key, required this.onCode});
  final ValueChanged<String> onCode;

  @override
  State<QrView> createState() => _QrViewState();
}

class _QrViewState extends State<QrView> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      controller: _controller,
      onDetect: (capture) {
        for (final b in capture.barcodes) {
          final v = b.rawValue;
          if (v != null && v.isNotEmpty) {
            widget.onCode(v);
            return;
          }
        }
      },
      errorBuilder: (context, error) {
        final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
        return Container(
          color: C.nightHigh,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: Text(
            denied
                ? 'Нет доступа к камере. Разреши его в настройках телефона: без QR-кода встать бесплатно не получится.'
                : 'Камера не запустилась. Закрой другие приложения с камерой и попробуй ещё раз.',
            textAlign: TextAlign.center,
            style: T.ui(14, color: C.mist),
          ),
        );
      },
    );
  }
}
