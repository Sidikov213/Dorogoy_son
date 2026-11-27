/// Форматирование по-русски без пакета intl.
abstract final class F {
  static const _monthsGen = [
    'января',
    'февраля',
    'марта',
    'апреля',
    'мая',
    'июня',
    'июля',
    'августа',
    'сентября',
    'октября',
    'ноября',
    'декабря',
  ];
  static const _monthsNom = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
  static const _monthsPrep = [
    'январе',
    'феврале',
    'марте',
    'апреле',
    'мае',
    'июне',
    'июле',
    'августе',
    'сентябре',
    'октябре',
    'ноябре',
    'декабре',
  ];
  static const _weekShort = ['пн', 'вт', 'ср', 'чт', 'пт', 'сб', 'вс'];
  static const weekLetters = ['П', 'В', 'С', 'Ч', 'П', 'С', 'В'];

  static String two(int n) => n.toString().padLeft(2, '0');
  static String hm(int h, int m) => '${two(h)}:${two(m)}';
  static String time(DateTime t) => hm(t.hour, t.minute);

  /// «сб, 28 ноября»
  static String dayMonth(DateTime t) => '${_weekShort[t.weekday - 1]}, ${t.day} ${_monthsGen[t.month - 1]}';

  /// «28.11, 07:40»
  static String stamp(DateTime t) => '${two(t.day)}.${two(t.month)}, ${time(t)}';

  static String monthName(int month) => _monthsNom[month - 1];
  static String monthGen(int month) => _monthsGen[month - 1];

  /// «ноябре» — для «в ноябре».
  static String monthPrep(int month) => _monthsPrep[month - 1];

  /// «1 000 ₽», «−50 ₽»
  static String rub(int v, {bool sign = false}) {
    final neg = v < 0;
    final s = v.abs().toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(' ');
      b.write(s[i]);
    }
    final prefix = neg ? '−' : (sign && v > 0 ? '+' : '');
    return '$prefix$b\u00A0₽';
  }

  /// «1 000» — число с разрядами, без знака рубля.
  static String num(int v) => rub(v).replaceAll('\u00A0₽', '');

  /// «через 9 ч 30 мин», «через 4 мин», «сейчас»
  static String until(DateTime from, DateTime to) {
    final d = to.difference(from);
    if (d.inSeconds <= 30) return 'сейчас';
    final mins = (d.inSeconds / 60).ceil();
    final h = mins ~/ 60;
    final m = mins % 60;
    if (h == 0) return 'через $m мин';
    if (h >= 24) {
      final days = h ~/ 24;
      return 'через $days ${plural(days, 'день', 'дня', 'дней')}';
    }
    return m == 0 ? 'через $h ч' : 'через $h ч $m мин';
  }

  static String plural(int n, String one, String few, String many) {
    final n10 = n % 10, n100 = n % 100;
    if (n10 == 1 && n100 != 11) return one;
    if (n10 >= 2 && n10 <= 4 && (n100 < 10 || n100 >= 20)) return few;
    return many;
  }

  /// «Будни», «Каждый день», «Пн, Ср, Пт», «Один раз»
  static String days(Set<int> days) {
    if (days.isEmpty) return 'Один раз';
    if (days.length == 7) return 'Каждый день';
    if (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) return 'Будни';
    if (days.length == 2 && days.containsAll({6, 7})) return 'Выходные';
    final sorted = days.toList()..sort();
    return sorted.map((d) => _cap(_weekShort[d - 1])).join(', ');
  }

  static String _cap(String s) => s[0].toUpperCase() + s.substring(1);

  /// «1,1»
  static String decimal(double v, {int digits = 1}) => v.toStringAsFixed(digits).replaceAll('.', ',');
}
