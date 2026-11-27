import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Веб-превью: камеры нет, показываем «видоискатель».
class QrView extends StatelessWidget {
  const QrView({super.key, required this.onCode});
  final ValueChanged<String> onCode;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2A2730), Color(0xFF141318), Color(0xFF221F27)],
        ),
      ),
      child: Center(
        child: Text(
          'Камера работает\nв приложении на телефоне',
          textAlign: TextAlign.center,
          style: T.ui(13, color: C.mist),
        ),
      ),
    );
  }
}
