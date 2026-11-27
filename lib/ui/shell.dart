import 'package:material_ui/material_ui.dart';

import '../state/scope.dart';
import 'balance/balance_screen.dart';
import 'home/alarm_editor.dart';
import 'home/home_screen.dart';
import 'kit.dart';
import 'settings/settings_screen.dart';
import 'summary/summary_screen.dart';
import 'theme.dart';

/// Три вкладки с текстовой навигацией внизу.
class Shell extends StatefulWidget {
  const Shell({super.key, this.initialTab = 0, this.openEditor = false, this.openSettings = false});
  final int initialTab;

  /// Для превью: сразу открыть редактор первого будильника или настройки.
  final bool openEditor;
  final bool openSettings;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late int _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    if (widget.openEditor || widget.openSettings) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.openSettings) {
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));
        } else {
          final alarms = AppScope.read(context).alarms;
          showAlarmEditor(context, alarm: alarms.isEmpty ? null : alarms.first);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return PopScope(
      // Пока звонит будильник, «Назад» ничего не закрывает.
      canPop: state.dueAlarms.isEmpty,
      child: Scaffold(
        extendBody: true,
        body: IndexedStack(
          index: _tab,
          children: [
            HomeScreen(onOpenBalance: () => setState(() => _tab = 1)),
            const BalanceScreen(),
            const SummaryScreen(),
          ],
        ),
        bottomNavigationBar: _NavBar(index: _tab, onTap: (i) => setState(() => _tab = i)),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static const _items = ['Будильники', 'Счёт', 'Итоги'];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [C.night.withValues(alpha: 0), C.night.withValues(alpha: 0.92), C.night],
          stops: const [0, 0.35, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 22, 14, 10),
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              color: C.nightRaised,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: C.nightLine),
            ),
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(
                    child: Pressable(
                      onTap: () => onTap(i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: i == index ? 5 : 0,
                            height: 5,
                            decoration: const BoxDecoration(color: C.ember, shape: BoxShape.circle),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _items[i],
                            style: T.ui(14, weight: FontWeight.w700, color: i == index ? C.moon : C.mist, height: 1.1),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
