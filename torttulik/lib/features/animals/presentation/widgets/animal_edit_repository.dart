import 'package:torttulik/core/network/api_client.dart';
import 'package:torttulik/features/animals/data/animal_mapper.dart';
import 'package:torttulik/features/animals/domain/animal.dart';

/// Данные животного для экрана редактирования.
class AnimalEditData {
  const AnimalEditData({
    required this.id,
    required this.tag,
    required this.name,
    required this.speciesLabel,
    required this.breedLabel,
    required this.ageText,
    required this.healthy,
    this.speciesId,
    this.speciesName,
    this.breedId,
    this.breedName,
    this.sex,
    this.birthDate,
    this.weightKg,
    this.penId,
    this.farmId,
    this.photoUrl,
    this.nextVaccination,
  });

  final int id;
  final String tag;
  final String name; // пусто, если клички нет
  final int? speciesId;
  final String? speciesName;
  final int? breedId;
  final String? breedName;
  final Sex? sex;
  final DateTime? birthDate;
  final bool healthy;
  final double? weightKg;
  final int? penId;
  final int? farmId;
  final String? photoUrl;

  /// Подписи для шапки: «КРС · казахская белоголовая · 3 года».
  final String speciesLabel;
  final String breedLabel;
  final String ageText;

  /// Ближайшая невыполненная вакцинация (для плашки в шапке).
  final DateTime? nextVaccination;
}

class AnimalEditRepository {
  final _api = ApiClient.instance;

  static String? _str(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;
  static int? _int(dynamic v) => v is int ? v : int.tryParse('${v ?? ''}');
  static DateTime? _date(dynamic v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _ageText(int? n) {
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

  /// GET /animals/{id}/card (то, что уже работает на карточке) + GET /animals/{id}
  /// (если сервер его отдаёт — из него берём id вида, породы, загона и хозяйства).
  Future<AnimalEditData> load(int id) async {
    final r = await Future.wait<dynamic>([
      _api.get('/animals/$id/card'),
      _api.get('/animals/$id').catchError((_) => null),
    ]);

    final card = r[0] is Map
        ? (r[0] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final raw = r[1] is Map
        ? (r[1] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final j = <String, dynamic>{...card, ...raw};

    final speciesName = _str(j['species_name']);
    final species = speciesFromName(speciesName);
    final birthRaw = _str(j['birth_date']);

    double? weight = (j['last_weight_kg'] as num?)?.toDouble();
    if (weight == null && card['weights'] is List) {
      final ws = (card['weights'] as List).whereType<Map>().toList()
        ..sort(
          (a, b) => ('${b['measured_at']}').compareTo('${a['measured_at']}'),
        );
      if (ws.isNotEmpty) weight = (ws.first['weight_kg'] as num?)?.toDouble();
    }

    DateTime? nextVacc;
    if (card['vaccinations'] is List) {
      for (final v in (card['vaccinations'] as List).whereType<Map>()) {
        if (v['done_at'] != null) continue;
        final p = _date(v['planned_at']);
        if (p != null && (nextVacc == null || p.isBefore(nextVacc)))
          nextVacc = p;
      }
    }

    final health = (_str(j['health_status']) ?? 'HEALTHY').toUpperCase();

    return AnimalEditData(
      id: id,
      tag: _str(j['tag_number']) ?? '',
      name: _str(j['name']) ?? '',
      speciesId: _int(j['species_id']),
      speciesName: speciesName,
      breedId: _int(j['breed_id']),
      breedName: _str(j['breed_name']),
      sex: sexFromGender(j['gender'] as String?),
      birthDate: birthRaw == null ? null : DateTime.tryParse(birthRaw),
      healthy: health == 'HEALTHY',
      weightKg: weight,
      penId: _int(j['pen_id']),
      farmId: _int(j['farm_id']),
      photoUrl: _str(j['photo_url']),
      speciesLabel: species == Species.other
          ? (speciesName ?? 'Вид не указан')
          : species.label,
      breedLabel: _str(j['breed_name']) ?? 'порода не указана',
      ageText: _ageText(ageYearsFromBirth(birthRaw)),
      nextVaccination: nextVacc,
    );
  }

  /// PATCH /animals/{id} — отправляем только изменившиеся поля.
  Future<void> update(int id, Map<String, dynamic> changes) async {
    await _api.patch('/animals/$id', body: changes);
  }

  /// POST /animals/{id}/weights — вес хранится как история замеров, поэтому новый вес — новый замер.
  Future<void> addWeight(int id, double kg) async {
    await _api.post(
      '/animals/$id/weights',
      body: {
        'weight_kg': kg,
        'measured_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  static String ymd(DateTime d) => _ymd(d);
}
