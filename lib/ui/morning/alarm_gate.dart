import 'package:material_ui/material_ui.dart';

import '../../model/morning.dart';
import '../../state/app_state.dart';
import '../../state/scope.dart';
import 'morning_flow.dart';

/// Накрывает всё приложение утренним сценарием, когда звонит будильник.
class AlarmGate extends StatefulWidget {
  const AlarmGate({super.key, required this.child, this.previewStep, this.previewResult});
  final Widget child;
  final MorningStep? previewStep;
  final LedgerEntry? previewResult;

  @override
  State<AlarmGate> createState() => _AlarmGateState();
}

class _AlarmGateState extends State<AlarmGate> {
  AppState? _state;
  int? _activeId;
  bool _usedPreview = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.read(context);
    if (!identical(s, _state)) {
      _state?.removeListener(_sync);
      _state = s..addListener(_sync);
      WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    }
  }

  @override
  void dispose() {
    _state?.removeListener(_sync);
    super.dispose();
  }

  void _sync() {
    final s = _state;
    if (!mounted || s == null || !s.loaded || !s.data.onboarded || _activeId != null) return;
    if (widget.previewStep != null && !_usedPreview && s.alarms.isNotEmpty) {
      final due = s.dueAlarms;
      setState(() => _activeId = due.isNotEmpty ? due.first.id : (s.alarm(1)?.id ?? s.alarms.first.id));
      return;
    }
    final due = s.dueAlarms;
    if (due.isNotEmpty) setState(() => _activeId = due.first.id);
  }

  void _done() {
    if (!mounted) return;
    setState(() => _activeId = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  Widget build(BuildContext context) {
    final id = _activeId;
    MorningStep? step;
    LedgerEntry? result;
    if (id != null && !_usedPreview && widget.previewStep != null) {
      step = widget.previewStep;
      result = widget.previewResult;
      _usedPreview = true;
    }
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (id != null)
          Positioned.fill(
            child: MorningFlow(key: ValueKey(id), alarmId: id, onDone: _done, initialStep: step, initialResult: result),
          ),
      ],
    );
  }
}
