class SpeciesShare {
  const SpeciesShare({
    required this.label,
    required this.count,
    required this.percent,
  });

  final String label; // КРС, Овцы, Лошади…
  final int count;
  final int percent;
}

class FarmPassport {
  const FarmPassport({
    required this.id,
    required this.name,
    required this.total,
    required this.species,
    this.typeLabel,
    this.typeCode,
    this.regionName,
    this.katoCode,
    this.description,
  });

  final int? id;
  final String name;
  final int total;

  /// По убыванию; не больше четырёх (остальные собраны в «Прочие»).
  final List<SpeciesShare> species;
  final String? typeLabel;

  /// Код типа как на сервере (peasant, individual, llp…); null — не пришёл.
  final String? typeCode;
  final String? regionName;
  final String? katoCode;
  final String? description;
}

/// Тип хозяйства для выпадающего списка. Коды — предположение, сверь с /docs.
class FarmType {
  const FarmType(this.code, this.label);

  final String code;
  final String label;

  static const all = [
    FarmType('peasant', 'Крестьянское хозяйство'),
    FarmType('individual', 'Физическое лицо'),
    FarmType('llp', 'ТОО'),
  ];

  /// Находит тип по коду или названию, которые прислал сервер.
  static FarmType? match(String? raw) {
    if (raw == null) return null;
    final l = raw.toLowerCase();
    for (final t in all) {
      if (t.code == l || t.label.toLowerCase() == l) return t;
    }
    if (l.contains('peasant') || l.contains('farmer') || l.contains('крестьян'))
      return all[0];
    if (l.contains('individual') || l.contains('person') || l.contains('физ'))
      return all[1];
    if (l.contains('llp') ||
        l.contains('legal') ||
        l.contains('company') ||
        l.contains('тоо'))
      return all[2];
    return null;
  }
}
