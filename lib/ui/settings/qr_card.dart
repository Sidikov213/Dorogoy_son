import 'dart:typed_data';

import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../kit.dart';
import '../receipt.dart';
import '../theme.dart';

/// Личный QR-код на «бумаге» — его печатают и вешают в ванной.
class QrCard extends StatelessWidget {
  const QrCard({super.key, required this.data, this.size = 200});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tail = data.length > 6 ? data.substring(data.length - 6) : data;
    return Receipt(
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
      children: [
        Text(
          'ДОРОГОЙ СОН',
          textAlign: TextAlign.center,
          style: T.mono(13, weight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        Center(
          child: QrImageView(
            data: data,
            size: size,
            padding: EdgeInsets.zero,
            backgroundColor: Colors.transparent,
            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.ink),
            dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.ink),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Повесь меня в ванной',
          textAlign: TextAlign.center,
          style: T.serif(22, color: C.ink, italic: true, weight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          'код ···$tail',
          textAlign: TextAlign.center,
          style: T.mono(11, color: C.inkSoft),
        ),
      ],
    );
  }
}

/// Отдаёт QR-код картинкой для печати (PNG на «бумаге» с подписью).
Future<void> shareQr(BuildContext context, String data) async {
  try {
    final bytes = await _renderPng(data);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: 'image/png', name: 'dorogoy-son-qr.png')],
        fileNameOverrides: const ['dorogoy-son-qr.png'],
        text: 'Мой QR-код для «Дорогого сна». Распечатать и повесить в ванной.',
      ),
    );
  } catch (e) {
    if (context.mounted) toast(context, 'Не получилось поделиться: $e');
  }
}

Future<Uint8List> _renderPng(String data) async {
  const w = 1200.0, h = 1600.0;
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = C.paper);

  void text(String s, TextStyle style, double y) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: w - 160);
    tp.paint(canvas, Offset((w - tp.width) / 2, y));
  }

  text('ДОРОГОЙ СОН', T.mono(54, weight: FontWeight.w600), 110);
  final qr = QrPainter(
    data: data,
    version: QrVersions.auto,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: C.ink),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: C.ink),
  );
  canvas.save();
  canvas.translate(200, 260);
  qr.paint(canvas, const Size(800, 800));
  canvas.restore();
  text('Повесь меня в ванной', T.serif(92, color: C.ink, italic: true, weight: FontWeight.w600), 1130);
  text('Утром отсканируй — и встал бесплатно.', T.ui(40, color: C.inkSoft), 1270);
  final pic = rec.endRecording();
  final img = await pic.toImage(w.toInt(), h.toInt());
  final bd = await img.toByteData(format: ui.ImageByteFormat.png);
  return bd!.buffer.asUint8List();
}
