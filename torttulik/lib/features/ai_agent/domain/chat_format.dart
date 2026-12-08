const _monthsCapital = [
  'Января',
  'Февраля',
  'Марта',
  'Апреля',
  'Мая',
  'Июня',
  'Июля',
  'Августа',
  'Сентября',
  'Октября',
  'Ноября',
  'Декабря',
];

String _two(int n) => n.toString().padLeft(2, '0');

/// «Сегодня 5 Октября» — как на макете.
String todayHeader([DateTime? now]) {
  final d = now ?? DateTime.now();
  return 'Сегодня ${d.day} ${_monthsCapital[d.month - 1]}';
}

/// «Сегодня, 14:05», «Вчера, 09:30», «5 октября, 18:20»
String conversationWhen(DateTime? d) {
  if (d == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final time = '${_two(d.hour)}:${_two(d.minute)}';
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Сегодня, $time';
  if (diff == 1) return 'Вчера, $time';
  return '${d.day} ${_monthsCapital[d.month - 1].toLowerCase()}, $time';
}
