import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'model/morning.dart';
import 'state/app_state.dart';
import 'state/scope.dart';
import 'ui/kit.dart';
import 'ui/morning/alarm_gate.dart';
import 'ui/morning/morning_flow.dart';
import 'ui/onboarding/onboarding_screen.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

/// Что показать сразу (для превью дизайна в вебе). В приложении не используется.
class StartAt {
  const StartAt({
    this.tab = 0,
    this.onboardingPage,
    this.morningStep,
    this.morningResult,
    this.openEditor = false,
    this.openSettings = false,
  });
  final int tab;
  final bool openEditor;
  final bool openSettings;
  final int? onboardingPage;
  final MorningStep? morningStep;
  final LedgerEntry? morningResult;
}

class DorogoySonApp extends StatefulWidget {
  const DorogoySonApp({super.key, required this.state, this.startAt = const StartAt()});
  final AppState state;
  final StartAt startAt;

  @override
  State<DorogoySonApp> createState() => _DorogoySonAppState();
}

class _DorogoySonAppState extends State<DorogoySonApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.state.startTicker();
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: C.night,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) widget.state.reconcile();
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.startAt;
    return AppScope(
      state: widget.state,
      child: MaterialApp(
        title: 'Дорогой сон',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (context, child) => AlarmGate(
          previewStep: start.morningStep,
          previewResult: start.morningResult,
          child: child ?? const SizedBox.shrink(),
        ),
        home: _Root(start: start),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root({required this.start});
  final StartAt start;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final Widget page;
    if (!state.loaded) {
      page = const Scaffold(
        key: ValueKey('splash'),
        body: NightBackdrop(child: SizedBox.expand()),
      );
    } else if (!state.data.onboarded) {
      page = OnboardingScreen(key: const ValueKey('onboarding'), initialPage: start.onboardingPage ?? 0);
    } else {
      page = Shell(
        key: const ValueKey('shell'),
        initialTab: start.tab,
        openEditor: start.openEditor,
        openSettings: start.openSettings,
      );
    }
    return AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: page);
  }
}
