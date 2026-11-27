import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../model/alarm.dart';
import '../../state/app_state.dart';
import '../../state/scope.dart';
import '../format.dart';
import '../kit.dart';
import '../theme.dart';

Future<void> showAlarmEditor(BuildContext context, {AlarmDef? alarm}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.black.withValues(alpha: 0.6),
    builder: (_) => AlarmEditor(alarm: alarm),
  );
}

class AlarmEditor extends StatefulWidget {
  const AlarmEditor({super.key, this.alarm});
  final AlarmDef? alarm;

  @override
  State<AlarmEditor> createState() => _AlarmEditorState();
}

class _AlarmEditorState extends State<AlarmEditor> {
  late int _hour = widget.alarm?.hour ?? 7;
  late int _minute = widget.alarm?.minute ?? 30;
  late Set<int> _days = {...?widget.alarm?.days};
  late final _label = TextEditingController(text: widget.alarm?.label ?? '');
  late final _hours = FixedExtentScrollController(initialItem: 24 * 50 + _hour);
  late final _minutes = FixedExtentScrollController(initialItem: 60 * 50 + _minute);
  bool _saving = false;

  bool get _isNew => widget.alarm == null;

  @override
  void initState() {
    super.initState();
    if (_isNew) _days = {1, 2, 3, 4, 5};
  }

  @override
  void dispose() {
    _label.dispose();
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    try {
      final a = widget.alarm;
      if (a == null) {
        await state.addAlarm(hour: _hour, minute: _minute, days: _days, label: _label.text);
      } else {
        await state.updateAlarm(a.id, hour: _hour, minute: _minute, days: _days, label: _label.text);
      }
      if (!mounted) return;
      final at = nextOccurrence(_hour, _minute, _days, state.now);
      Navigator.of(context).pop();
      toast(context, 'Зазвонит ${F.until(state.now, at)}');
    } on ActionRefused catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final state = AppScope.read(context);
    try {
      await state.deleteAlarm(widget.alarm!.id);
      if (mounted) Navigator.of(context).pop();
    } on ActionRefused catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final t = state.tariff;
    final at = nextOccurrence(_hour, _minute, _days, state.now);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: C.nightLine, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: Kicker(_isNew ? 'Новый будильник' : 'Будильник')),
                if (!_isNew) GhostButton(label: 'Удалить', color: C.ember, onTap: _delete),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 210,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 84,
                    decoration: BoxDecoration(
                      color: C.nightHigh,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: C.nightLine),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Wheel(controller: _hours, count: 24, onChanged: (v) => setState(() => _hour = v)),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(':', style: T.display(72, color: C.brass)),
                      ),
                      _Wheel(controller: _minutes, count: 60, onChanged: (v) => setState(() => _minute = v)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text('Зазвонит ${F.until(state.now, at)} · ${F.dayMonth(at)}', style: T.ui(14, color: C.mist)),
            ),
            const SizedBox(height: 26),
            const Kicker('Повтор'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var d = 1; d <= 7; d++)
                  _DayDot(
                    letter: F.weekLetters[d - 1],
                    on: _days.contains(d),
                    weekend: d >= 6,
                    onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, set) in [
                  ('Будни', {1, 2, 3, 4, 5}),
                  ('Каждый день', {1, 2, 3, 4, 5, 6, 7}),
                  ('Один раз', <int>{}),
                ])
                  _Preset(
                    label: label,
                    on: _days.length == set.length && _days.containsAll(set),
                    onTap: () => setState(() => _days = {...set}),
                  ),
              ],
            ),
            const SizedBox(height: 26),
            const Kicker('Подпись'),
            const SizedBox(height: 6),
            TextField(
              controller: _label,
              maxLength: 40,
              style: T.serif(26, italic: true),
              cursorColor: C.ember,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Например, «Зал в 8»',
                hintStyle: T.serif(26, italic: true, color: C.mistDeep),
                counterText: '',
                border: InputBorder.none,
                enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: C.nightLine)),
                focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: C.brass)),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: C.ember.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: C.ember.withValues(alpha: 0.3)),
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'Утром: ',
                      style: T.ui(14, weight: FontWeight.w700),
                    ),
                    TextSpan(
                      text:
                          'встал и отсканировал QR — 0 ₽, ещё 10 минут — ${F.rub(t.snooze)}, выключить — ${F.rub(t.dismiss)}. '
                          'Не подтвердишь за 30 минут — как «выключить».',
                      style: T.ui(14, color: C.mist),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),
            BigButton(
              label: _isNew ? 'Поставить' : 'Сохранить',
              trailing: F.hm(_hour, _minute),
              onTap: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}

class _Wheel extends StatelessWidget {
  const _Wheel({required this.controller, required this.count, required this.onChanged});
  final FixedExtentScrollController controller;
  final int count;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      child: ListWheelScrollView.useDelegate(
        controller: controller,
        itemExtent: 80,
        diameterRatio: 1.6,
        perspective: 0.004,
        overAndUnderCenterOpacity: 0.28,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: (i) {
          HapticFeedback.selectionClick();
          onChanged(i % count);
        },
        childDelegate: ListWheelChildLoopingListDelegate(
          children: [for (var i = 0; i < count; i++) Center(child: Text(F.two(i), style: T.display(72)))],
        ),
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.letter, required this.on, required this.weekend, required this.onTap});
  final String letter;
  final bool on;
  final bool weekend;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      scale: 0.9,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: on ? C.paper : Colors.transparent,
          border: Border.all(color: on ? C.paper : C.nightLine, width: 1.2),
        ),
        child: Text(
          letter,
          style: T.ui(
            14,
            weight: FontWeight.w800,
            color: on ? C.ink : (weekend ? C.ember.withValues(alpha: 0.8) : C.mist),
          ),
        ),
      ),
    );
  }
}

class _Preset extends StatelessWidget {
  const _Preset({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: on ? C.brass.withValues(alpha: 0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? C.brass : C.nightLine),
        ),
        child: Text(
          label,
          style: T.ui(13, weight: FontWeight.w700, color: on ? C.brass : C.mist),
        ),
      ),
    );
  }
}
