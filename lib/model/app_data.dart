import 'alarm.dart';
import 'morning.dart';
import 'tariff.dart';

/// Всё, что хранится на телефоне.
class AppData {
  AppData({
    this.onboarded = false,
    this.qrSecret = '',
    this.pendingQrSecret,
    this.tariff = Tariff.soft,
    this.pendingTariff,
    this.pendingTariffFrom,
    this.demoMode = false,
    List<AlarmDef>? alarms,
    List<LedgerEntry>? ledger,
  }) : alarms = alarms ?? [],
       ledger = ledger ?? [];

  bool onboarded;

  /// Содержимое личного QR-кода. Подъём засчитывается только по нему.
  String qrSecret;

  /// Новый код, который ещё не отсканирован с распечатки. До подтверждения работает старый.
  String? pendingQrSecret;
  Tariff tariff;

  /// Снижение уровня ждёт ближайшего понедельника, чтобы не дешеветь накануне подъёма.
  Tariff? pendingTariff;
  DateTime? pendingTariffFrom;

  /// Демо-режим: подъём можно подтвердить без QR и шагов (эмулятор, показ).
  bool demoMode;
  List<AlarmDef> alarms;
  List<LedgerEntry> ledger;

  int get balance => ledger.fold(0, (s, e) => s + e.balanceDelta);
  bool get hasToppedUp => ledger.any((e) => e.kind == EntryKind.topUp);
  int get nextReceiptNo => ledger.isEmpty ? 1 : ledger.last.no + 1;
  int get nextAlarmId => alarms.isEmpty ? 1 : alarms.map((a) => a.id).reduce((a, b) => a > b ? a : b) + 1;

  Map<String, dynamic> toJson() => {
    'v': 1,
    'onboarded': onboarded,
    'qrSecret': qrSecret,
    'pendingQrSecret': pendingQrSecret,
    'tariff': tariff.name,
    'pendingTariff': pendingTariff?.name,
    'pendingTariffFrom': pendingTariffFrom?.toIso8601String(),
    'demoMode': demoMode,
    'alarms': [for (final a in alarms) a.toJson()],
    'ledger': [for (final e in ledger) e.toJson()],
  };

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
    onboarded: j['onboarded'] as bool? ?? false,
    qrSecret: j['qrSecret'] as String? ?? '',
    pendingQrSecret: j['pendingQrSecret'] as String?,
    tariff: Tariff.fromName(j['tariff'] as String?),
    pendingTariff: j['pendingTariff'] == null ? null : Tariff.fromName(j['pendingTariff'] as String),
    pendingTariffFrom: j['pendingTariffFrom'] is String ? DateTime.tryParse(j['pendingTariffFrom'] as String) : null,
    demoMode: j['demoMode'] as bool? ?? false,
    alarms: [for (final a in (j['alarms'] as List? ?? const [])) AlarmDef.fromJson((a as Map).cast<String, dynamic>())],
    ledger: [
      for (final e in (j['ledger'] as List? ?? const [])) LedgerEntry.fromJson((e as Map).cast<String, dynamic>()),
    ],
  );
}

/// Начало ближайшего понедельника после [now].
DateTime nextMonday(DateTime now) {
  final daysAhead = 8 - now.weekday; // пн → 7, вс → 1
  return DateTime(now.year, now.month, now.day + daysAhead);
}
