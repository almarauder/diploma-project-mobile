import 'animal_details.dart';

// Чистая логика вкладки «Показатели»: без Flutter, только расчёты и форматирование.

const _monthsNominative = [
  'январь',
  'февраль',
  'март',
  'апрель',
  'май',
  'июнь',
  'июль',
  'август',
  'сентябрь',
  'октябрь',
  'ноябрь',
  'декабрь',
];

const _monthsGenitive = [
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

// подписи под столбцами: на 4–6 столбцах подлиннее, на 12 — по три буквы
const _monthsShort = [
  'Янв',
  'Фев',
  'Март',
  'Апр',
  'Май',
  'Июнь',
  'Июль',
  'Авг',
  'Сент',
  'Окт',
  'Нояб',
  'Дек',
];

const _monthsTiny = [
  'Янв',
  'Фев',
  'Мар',
  'Апр',
  'Май',
  'Июн',
  'Июл',
  'Авг',
  'Сен',
  'Окт',
  'Ноя',
  'Дек',
];

String _capitalize(String s) =>
    s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

int _monthIndex(DateTime d) => d.year * 12 + d.month - 1;

/// «420» или «420,5»
String fmtWeightNumber(double v) {
  final rounded = (v * 10).round() / 10;
  if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
  return rounded.toStringAsFixed(1).replaceAll('.', ',');
}

/// «420 кг»
String fmtKg(double v) => '${fmtWeightNumber(v)} кг';

/// «+12 кг», «−3,5 кг», «0 кг»
String fmtDeltaKg(double delta) {
  final rounded = (delta * 10).round() / 10;
  if (rounded == 0) return '0 кг';
  final sign = rounded > 0 ? '+' : '−';
  return '$sign${fmtWeightNumber(rounded.abs())} кг';
}

/// «+2,9%», «−1,2%»
String fmtPercent(double percent) {
  final rounded = (percent * 10).round() / 10;
  if (rounded == 0) return '0%';
  final sign = rounded > 0 ? '+' : '−';
  return '$sign${rounded.abs().toStringAsFixed(1).replaceAll('.', ',')}%';
}

/// «7 декабря 2026»
String fmtLongDate(DateTime d) =>
    '${d.day} ${_monthsGenitive[d.month - 1]} ${d.year}';

/// «7 декабря»
String fmtDayMonth(DateTime d) => '${d.day} ${_monthsGenitive[d.month - 1]}';

/// «1 запись», «2 записи», «5 записей»
String recordsCountText(int n) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  final word = (mod10 == 1 && mod100 != 11)
      ? 'запись'
      : (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14))
      ? 'записи'
      : 'записей';
  return '$n $word';
}

/// Один столбец графика — месяц и вес последнего замера в нём (null — замеров не было).
class MonthBar {
  const MonthBar({required this.year, required this.month, this.kg});

  final int year;
  final int month;
  final double? kg;

  String label(int barsCount) =>
      (barsCount > 6 ? _monthsTiny : _monthsShort)[month - 1];
}

/// Строка «Истории взвешиваний».
class HistoryRow {
  const HistoryRow({required this.date, required this.kg, this.delta});

  final DateTime date;
  final double kg;

  /// Изменение к предыдущему замеру; null у самого первого замера.
  final double? delta;
}

class WeightSeries {
  WeightSeries(List<WeightRecord> source, {double? fallbackKg})
    : _newestFirst = (source.where((w) => w.measuredAt != null).toList()
        ..sort((a, b) => b.measuredAt!.compareTo(a.measuredAt!))),
      _fallbackKg = fallbackKg;

  final List<WeightRecord> _newestFirst;
  final double? _fallbackKg;

  bool get isEmpty => _newestFirst.isEmpty;

  /// Текущий вес — последний замер; если замеров нет, то last_weight_kg из карточки.
  double? get current =>
      _newestFirst.isEmpty ? _fallbackKg : _newestFirst.first.kg;

  WeightRecord? get latest => _newestFirst.isEmpty ? null : _newestFirst.first;

  WeightRecord? get previous =>
      _newestFirst.length < 2 ? null : _newestFirst[1];

  /// Изменение между двумя последними замерами.
  double? get delta {
    final a = latest;
    final b = previous;
    return (a == null || b == null) ? null : a.kg - b.kg;
  }

  double? get deltaPercent {
    final a = latest;
    final b = previous;
    if (a == null || b == null || b.kg == 0) return null;
    return (a.kg - b.kg) / b.kg * 100;
  }

  /// «за сентябрь → октябрь» — если замеры в разных месяцах, иначе «за 5 сентября → 20 сентября».
  String? get deltaRange {
    final a = latest?.measuredAt;
    final b = previous?.measuredAt;
    if (a == null || b == null) return null;
    if (_monthIndex(a) != _monthIndex(b)) {
      return 'за ${_monthsNominative[b.month - 1]} → ${_monthsNominative[a.month - 1]}';
    }
    return 'за ${fmtDayMonth(b)} → ${fmtDayMonth(a)}';
  }

  /// Месяц последнего замера — правый край графика.
  DateTime get _anchor => latest?.measuredAt ?? DateTime.now();

  /// [months] столбцов, заканчивая месяцем последнего замера.
  List<MonthBar> bars(int months) {
    final anchor = _monthIndex(_anchor);
    final result = <MonthBar>[];
    for (var i = months - 1; i >= 0; i--) {
      final idx = anchor - i;
      final year = idx ~/ 12;
      final month = idx % 12 + 1;
      double? kg;
      for (final w in _newestFirst) {
        if (_monthIndex(w.measuredAt!) == idx) {
          kg = w
              .kg; // список от новых к старым — первый и есть последний замер месяца
          break;
        }
      }
      result.add(MonthBar(year: year, month: month, kg: kg));
    }
    return result;
  }

  /// Единая шкала: ближайшее сверху число, кратное 50 (420 → 450).
  static double scaleMax(List<MonthBar> bars) {
    var max = 0.0;
    for (final b in bars) {
      final v = b.kg;
      if (v != null && v > max) max = v;
    }
    final scale = (max / 50).ceil() * 50.0;
    return scale < 50 ? 50 : scale;
  }

  /// «июль — октябрь 2026» или «ноябрь 2025 — февраль 2026»
  static String rangeTitle(List<MonthBar> bars) {
    final first = bars.first;
    final last = bars.last;
    final from = _monthsNominative[first.month - 1];
    final to = _monthsNominative[last.month - 1];
    if (first.year == last.year) return '$from — $to ${last.year}';
    return '$from ${first.year} — $to ${last.year}';
  }

  /// Замеры внутри окна из [months] месяцев (новые сверху) с изменением к предыдущему замеру.
  List<HistoryRow> history(int months) {
    final startIdx = _monthIndex(_anchor) - months + 1;
    final rows = <HistoryRow>[];
    for (var i = 0; i < _newestFirst.length; i++) {
      final w = _newestFirst[i];
      if (_monthIndex(w.measuredAt!) < startIdx) break;
      final older = i + 1 < _newestFirst.length ? _newestFirst[i + 1] : null;
      rows.add(
        HistoryRow(
          date: w.measuredAt!,
          kg: w.kg,
          delta: older == null ? null : w.kg - older.kg,
        ),
      );
    }
    return rows;
  }

  /// «Октябрь», если все замеры в разных месяцах; иначе «5 октября».
  static List<String> historyLabels(List<HistoryRow> rows) {
    final months = {for (final r in rows) r.date.year * 12 + r.date.month};
    final distinct = months.length == rows.length;
    return [
      for (final r in rows)
        distinct
            ? _capitalize(_monthsNominative[r.date.month - 1])
            : fmtDayMonth(r.date),
    ];
  }
}
