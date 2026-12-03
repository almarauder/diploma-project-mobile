import '../domain/animal.dart';

/// ВАЖНО: здесь сопоставление значений backend с нашими. Если что-то отображается
/// неверно (пол, статус, вид) — править нужно только этот файл.

Species speciesFromName(String? name) {
  final s = (name ?? '').toLowerCase();
  if (s.contains('крс') ||
      s.contains('крупн') ||
      s.contains('коров') ||
      s.contains('бык'))
    return Species.cattle;
  if (s.contains('овц') || s.contains('баран')) return Species.sheep;
  if (s.contains('лошад') || s.contains('конь')) return Species.horse;
  if (s.contains('верблюд')) return Species.camel;
  if (s.contains('коз')) return Species.goat;
  return Species.other;
}

Sex? sexFromGender(String? gender) {
  final s = (gender ?? '').toLowerCase().trim();
  if (s.isEmpty) return null;
  if (s == 'ж' ||
      s.startsWith('f') ||
      s.contains('жен') ||
      s.contains('самк') ||
      s.contains('коров'))
    return Sex.female;
  if (s == 'м' ||
      s.startsWith('m') ||
      s.contains('муж') ||
      s.contains('самец') ||
      s.contains('бык'))
    return Sex.male;
  return null;
}

AnimalStatus statusFromHealth(String? healthStatus, String? status) {
  final s = '${healthStatus ?? ''} ${status ?? ''}'.toLowerCase();
  if (s.contains('unhealthy') ||
      s.contains('sick') ||
      s.contains('ill') ||
      s.contains('бол')) {
    return AnimalStatus.sick;
  }
  if (s.contains('vacc') || s.contains('вакц'))
    return AnimalStatus.needsVaccination;
  return AnimalStatus.healthy;
}

int? ageYearsFromBirth(String? birthDate) {
  final d = birthDate == null ? null : DateTime.tryParse(birthDate);
  if (d == null) return null;
  final now = DateTime.now();
  var years = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) years--;
  return years < 0 ? 0 : years;
}

Animal animalFromJson(
  Map<String, dynamic> j, {
  required Map<int, String> speciesNames,
  required Map<int, String> breedNames,
  required Map<int, String> penNames,
  required Set<int> plannedVaccinationAnimalIds,
}) {
  final id = j['id'] as int;
  final tag = (j['tag_number'] ?? j['inj_number'] ?? j['rfid_chip']) as String?;
  final name = j['name'] as String?;
  final speciesName = speciesNames[j['species_id'] as int?];

  return Animal(
    id: '$id',
    name: (name != null && name.trim().isNotEmpty)
        ? name
        : (tag ?? 'Без клички'),
    tag: tag ?? '—',
    species: speciesFromName(speciesName),
    breed:
        breedNames[j['breed_id'] as int?] ?? speciesName ?? 'порода не указана',
    status: statusFromHealth(
      j['health_status'] as String?,
      j['status'] as String?,
    ),
    vaccinationPlanned: plannedVaccinationAnimalIds.contains(id),
    ageYears: ageYearsFromBirth(j['birth_date'] as String?),
    sex: sexFromGender(j['gender'] as String?),
    pen: penNames[j['pen_id'] as int?],
    photo: j['photo_url'] as String?,
  );
}
