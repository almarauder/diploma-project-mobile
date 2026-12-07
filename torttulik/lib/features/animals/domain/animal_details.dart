import 'animal.dart';

class VaccinationRecord {
  const VaccinationRecord({required this.name, this.plannedAt, this.doneAt});

  final String name;
  final DateTime? plannedAt;
  final DateTime? doneAt;

  bool get isDone => doneAt != null;
}

class InspectionRecord {
  const InspectionRecord({
    required this.title,
    this.date,
    this.result,
    this.note,
  });

  final String title;
  final DateTime? date;
  final String? result;
  final String? note;
}

class WeightRecord {
  const WeightRecord({required this.kg, this.measuredAt});

  final double kg;
  final DateTime? measuredAt;
}

/// Полная карточка животного (ответ GET /animals/{id}/card).
class AnimalDetails {
  const AnimalDetails({
    required this.id,
    required this.name,
    required this.speciesLabel,
    required this.breed,
    required this.status,
    required this.vaccinations,
    required this.inspections,
    required this.weights,
    this.tag,
    this.inj,
    this.photoUrl,
    this.sex,
    this.ageYears,
    this.farmName,
    this.region,
    this.lastWeightKg,
  });

  final int id;
  final String name;
  final String? tag; // короткая бирка, например KZ 0001
  final String? inj; // ИНЖ, например KZ 02 0000 0001
  final String? photoUrl;
  final String speciesLabel;
  final Sex? sex;
  final String breed;
  final int? ageYears;
  final String? farmName;
  final String? region;
  final AnimalStatus status;
  final double? lastWeightKg;
  final List<VaccinationRecord> vaccinations;
  final List<InspectionRecord> inspections;
  final List<WeightRecord> weights;

  /// Длинный номер — под именем и в паспорте.
  String get passportNumber => inj ?? tag ?? '—';

  /// Короткий номер — на фото.
  String get shortTag => tag ?? inj ?? '—';

  /// «до года», «1 год», «3 года», «5 лет»
  String get ageText {
    final n = ageYears;
    if (n == null) return 'возраст не указан';
    if (n == 0) return 'до года';
    final mod10 = n % 10;
    final mod100 = n % 100;
    final word = (mod10 == 1 && mod100 != 11)
        ? 'год'
        : (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14))
        ? 'года'
        : 'лет';
    return '$n $word';
  }
}
