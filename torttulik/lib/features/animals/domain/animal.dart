enum Species { cattle, sheep, horse, camel, goat, other }

enum AnimalStatus { healthy, sick, needsVaccination }

enum Sex { female, male }

enum AgeGroup { under1, from1to3, over3 }

/// «1 животное», «5 животных»
String animalsWord(int n) =>
    (n % 10 == 1 && n % 100 != 11) ? 'животное' : 'животных';

extension SpeciesLabel on Species {
  String get label => switch (this) {
    Species.cattle => 'КРС',
    Species.sheep => 'Овцы',
    Species.horse => 'Лошади',
    Species.camel => 'Верблюды',
    Species.goat => 'Козы',
    Species.other => 'Другое',
  };
}

extension AnimalStatusLabel on AnimalStatus {
  String get label => switch (this) {
    AnimalStatus.healthy => 'Здоров',
    AnimalStatus.sick => 'Болен',
    AnimalStatus.needsVaccination => 'Нужна вакцинация',
  };
}

extension SexLabel on Sex {
  String get label => switch (this) {
    Sex.female => 'Самка',
    Sex.male => 'Самец',
  };
}

extension AgeGroupLabel on AgeGroup {
  String get label => switch (this) {
    AgeGroup.under1 => 'До 1 года',
    AgeGroup.from1to3 => '1–3 года',
    AgeGroup.over3 => 'Старше 3 лет',
  };
}

class Animal {
  const Animal({
    required this.id,
    required this.name,
    required this.tag,
    required this.species,
    required this.breed,
    required this.status,
    required this.vaccinationPlanned,
    this.ageYears,
    this.sex,
    this.pen,
    this.photo,
  });

  final String id;
  final String name;
  final String tag; // номер бирки
  final Species species;
  final String breed;
  final AnimalStatus status;
  final bool vaccinationPlanned; // есть запланированная вакцинация
  final int? ageYears; // null — дата рождения неизвестна
  final Sex? sex;
  final String? pen; // загон

  /// Ссылка http(s) или путь к asset. null — placeholder.
  final String? photo;

  AgeGroup? get ageGroup {
    final n = ageYears;
    if (n == null) return null;
    return n < 1
        ? AgeGroup.under1
        : n <= 3
        ? AgeGroup.from1to3
        : AgeGroup.over3;
  }

  /// «до года», «1 год», «4 года», «5 лет»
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
