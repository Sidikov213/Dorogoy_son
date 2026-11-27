import 'dart:async';

import 'package:alarm/alarm.dart';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alarm_engine.dart';

AlarmEngine createEngine() => _PluginAlarmEngine();

class _PluginAlarmEngine implements AlarmEngine {
  final _ringing = StreamController<Set<int>>.broadcast();
  Set<int> _now = {};

  @override
  Future<void> init() async {
    await Alarm.init();
    await Alarm.setWarningNotificationOnKill(
      'Дорогой сон закрыт',
      'Открой приложение, иначе будильник может не зазвонить. А штраф всё равно спишется.',
    );
    Alarm.ringing.listen((set) {
      _now = {for (final a in set.alarms) a.id};
      _ringing.add(_now);
    });
  }

  @override
  Set<int> get ringingNow => _now;

  @override
  Stream<Set<int>> get ringing => _ringing.stream;

  @override
  Future<void> schedule({required int id, required DateTime at, required String title, required String body}) async {
    final settings = AlarmSettings(
      id: id,
      dateTime: at,
      assetAudioPath: 'assets/sounds/alarm.wav',
      loopAudio: true,
      vibrate: true,
      warningNotificationOnKill: true,
      androidFullScreenIntent: true,
      // Смахнуть приложение из недавних — не способ выключить будильник.
      androidStopAlarmOnTermination: false,
      volumeSettings: VolumeSettings.fade(volume: 0.9, fadeDuration: const Duration(seconds: 6), volumeEnforced: true),
      // Ни «Стоп», ни «Отложить» в уведомлении: только через приложение.
      notificationSettings: NotificationSettings(title: title, body: body, androidStopAlarmOnDismiss: false),
    );
    try {
      await Alarm.set(alarmSettings: settings);
    } catch (e) {
      debugPrint('Alarm.set failed: $e');
      rethrow;
    }
  }

  @override
  Future<void> cancel(int id) async {
    try {
      await Alarm.stop(id);
    } catch (e) {
      debugPrint('Alarm.stop failed: $e');
    }
  }

  @override
  Future<List<String>> ensurePermissions() async {
    final missing = <String>[];
    if (defaultTargetPlatform != TargetPlatform.android) return missing;
    try {
      final n = await Permission.notification.request();
      if (!n.isGranted) missing.add('уведомления');
      final exact = await Permission.scheduleExactAlarm.status;
      if (!exact.isGranted) {
        final r = await Permission.scheduleExactAlarm.request();
        if (!r.isGranted) missing.add('точные будильники');
      }
    } catch (e) {
      debugPrint('permissions: $e');
    }
    return missing;
  }
}
