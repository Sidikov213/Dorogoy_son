/// Чем закончилось одно действие утром.
enum MorningAction {
  woke('Встал', 'встал вовремя'),
  snoozed('Отложил', 'ещё 10 минут'),
  dismissed('Выключил', 'выключил совсем'),
  missed('Не подтвердил', 'не подтвердил подъём');

  const MorningAction(this.title, this.phrase);
  final String title;
  final String phrase;

  bool get isPaid => this != woke;

  static MorningAction fromName(String? n) =>
      MorningAction.values.firstWhere((a) => a.name == n, orElse: () => MorningAction.missed);
}

/// Запись в журнале: подъём, штраф или пополнение.
class LedgerEntry {
  const LedgerEntry({
    required this.no,
    required this.at,
    required this.kind,
    required this.amount,
    this.action,
    this.alarmId,
  });

  /// Сквозной номер чека.
  final int no;
  final DateTime at;
  final EntryKind kind;

  /// Рубли: штраф (положительный) или пополнение (положительный).
  final int amount;
  final MorningAction? action;
  final int? alarmId;

  /// Как запись меняет баланс.
  int get balanceDelta => kind == EntryKind.morning ? -amount : amount;

  Map<String, dynamic> toJson() => {
    'no': no,
    'at': at.toIso8601String(),
    'kind': kind.name,
    'amount': amount,
    'action': action?.name,
    'alarmId': alarmId,
  };

  factory LedgerEntry.fromJson(Map<String, dynamic> j) => LedgerEntry(
    no: j['no'] as int,
    at: DateTime.parse(j['at'] as String),
    kind: EntryKind.values.firstWhere((k) => k.name == j['kind'], orElse: () => EntryKind.morning),
    amount: j['amount'] as int? ?? 0,
    action: j['action'] == null ? null : MorningAction.fromName(j['action'] as String),
    alarmId: j['alarmId'] as int?,
  );
}

enum EntryKind { morning, topUp, gift }
