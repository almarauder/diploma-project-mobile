import 'animal.dart';

const Object _unset = Object();

/// Что передаём на экран фильтров: текущие фильтры + данные для подсчёта.
class AnimalFiltersArgs {
  const AnimalFiltersArgs({
    required this.initial,
    required this.animals,
    required this.pens,
  });

  final AnimalFilters initial;
  final List<Animal> animals;
  final List<String> pens;
}

/// Все фильтры списка животных. Пустые значения = «любое».
class AnimalFilters {
  const AnimalFilters({
    this.species = const {},
    this.sex,
    this.age,
    this.status,
    this.vaccinationPlanned = false,
    this.noVaccinationPlanned = false,
    this.pen,
  });

  final Set<Species> species; // пусто = все виды
  final Sex? sex;
  final AgeGroup? age;
  final AnimalStatus? status;
  final bool vaccinationPlanned; // «Запланированные»
  final bool noVaccinationPlanned; // «Без запланированной вакцинации»
  final String? pen; // null = все загоны

  bool get isEmpty =>
      species.isEmpty &&
      sex == null &&
      age == null &&
      status == null &&
      !vaccinationPlanned &&
      !noVaccinationPlanned &&
      pen == null;

  AnimalFilters copyWith({
    Set<Species>? species,
    Object? sex = _unset,
    Object? age = _unset,
    Object? status = _unset,
    bool? vaccinationPlanned,
    bool? noVaccinationPlanned,
    Object? pen = _unset,
  }) {
    return AnimalFilters(
      species: species ?? this.species,
      sex: identical(sex, _unset) ? this.sex : sex as Sex?,
      age: identical(age, _unset) ? this.age : age as AgeGroup?,
      status: identical(status, _unset) ? this.status : status as AnimalStatus?,
      vaccinationPlanned: vaccinationPlanned ?? this.vaccinationPlanned,
      noVaccinationPlanned: noVaccinationPlanned ?? this.noVaccinationPlanned,
      pen: identical(pen, _unset) ? this.pen : pen as String?,
    );
  }

  bool matches(Animal a) {
    if (species.isNotEmpty && !species.contains(a.species)) return false;
    if (sex != null && a.sex != sex) return false;
    if (age != null && a.ageGroup != age) return false;
    if (status != null && a.status != status) return false;
    // Обе галочки вместе = без ограничения
    if (vaccinationPlanned && !noVaccinationPlanned && !a.vaccinationPlanned)
      return false;
    if (noVaccinationPlanned && !vaccinationPlanned && a.vaccinationPlanned)
      return false;
    if (pen != null && a.pen != pen) return false;
    return true;
  }
}
