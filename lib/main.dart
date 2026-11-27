import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'dev/preview.dart';
import 'services/alarm_engine.dart';
import 'services/store.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Веб-сборка — только для превью дизайна: ?preview=home|ring|…
  if (kIsWeb) {
    final scene = Uri.base.queryParameters['preview'];
    if (scene != null) return runApp(await buildPreview(scene));
  }
  final state = AppState(engine: AlarmEngine.create(), store: PrefsStore());
  runApp(DorogoySonApp(state: state));
  await state.load();
}
