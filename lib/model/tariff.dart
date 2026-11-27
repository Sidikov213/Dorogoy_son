/// «Уровень боли»: сколько стоит отложить и выключить будильник.
enum Tariff {
  soft(title: 'Мягкий', snooze: 30, dismiss: 50, note: 'Чтобы привыкнуть'),
  serious(title: 'Серьёзный', snooze: 90, dismiss: 199, note: 'Уже жалко'),
  hard(title: 'Жёсткий', snooze: 300, dismiss: 500, note: 'Встанешь точно');

  const Tariff({required this.title, required this.snooze, required this.dismiss, required this.note});

  final String title;

  /// Цена «Ещё 10 минут», ₽.
  final int snooze;

  /// Цена «Выключить совсем», ₽.
  final int dismiss;

  final String note;

  bool isCheaperThan(Tariff other) => index < other.index;

  static Tariff fromName(String? name) => Tariff.values.firstWhere((t) => t.name == name, orElse: () => Tariff.soft);
}

/// Сколько минут даёт «Отложить».
const snoozeMinutes = 10;

/// Будильник, который звонит дольше этого и не подтверждён, считается выключенным.
const missedAfter = Duration(minutes: 30);

/// Сколько шагов нужно пройти после QR-кода.
const stepsRequired = 20;

/// Подарок при первом запуске (демо-монеты).
const welcomeGift = 300;

/// Пакеты пополнения (демо).
const topUpPacks = [100, 300, 500, 1000];
