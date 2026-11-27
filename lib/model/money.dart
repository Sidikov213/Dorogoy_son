/// Куда уходит штраф. Комиссия магазина 15%, остаток делится 70/30:
/// приюту и на работу сервиса.
class FineSplit {
  const FineSplit({required this.store, required this.shelter, required this.service});

  final int store;
  final int shelter;
  final int service;

  int get total => store + shelter + service;

  static const storeRate = 0.15;
  static const shelterRate = 0.70;

  /// Делит сумму в рублях так, что части в сумме всегда дают исходную сумму.
  factory FineSplit.of(int amount) {
    if (amount <= 0) return const FineSplit(store: 0, shelter: 0, service: 0);
    final store = (amount * storeRate).round();
    final net = amount - store;
    final shelter = (net * shelterRate).round();
    return FineSplit(store: store, shelter: shelter, service: net - shelter);
  }
}

/// Цена килограмма корма для пересчёта «сколько это в корме». Оценка.
const feedRubPerKg = 150;
