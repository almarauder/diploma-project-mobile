import '../../../core/network/api_client.dart';
import '../../../core/sync/sync_queue.dart';
import '../domain/animal.dart';
import '../domain/animal_details.dart';
import 'animal_mapper.dart';

class AnimalCardRepository {
  final _api = ApiClient.instance;

  List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];

  DateTime? _date(dynamic v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// GET /animals/{id}/card + справочник КАТО для названия области.
  Future<AnimalDetails> load(int id) async {
    final r = await Future.wait<dynamic>([
      _api.get('/animals/$id/card'),
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
    ]);
    return _parse(r[0] as Map<String, dynamic>, _list(r[1]));
  }

  /// Отправляет запрос; если нет связи с сервером — кладёт в офлайн-очередь
  /// (она уйдёт на экране «Синхронизация»). Ошибки данных (4xx) пробрасываются в форму.
  Future<void> _postOrQueue(
    SyncKind kind,
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      await _api.post(path, body: body);
    } on ApiException catch (e) {
      if (e.statusCode != null) rethrow;
      await SyncQueue.instance.enqueue(kind, path, body);
    }
  }

  /// POST /vet/inspections — «запись здоровья» это осмотр.
  Future<void> addHealthRecord({
    required int animalId,
    required String title,
    String? result,
    String? note,
  }) => _postOrQueue(SyncKind.inspection, '/vet/inspections', {
    'animal_id': animalId,
    'title': title,
    'inspected_at': _ymd(DateTime.now()),
    if (result != null && result.isNotEmpty) 'result': result,
    if (note != null && note.isNotEmpty) 'note': note,
  });

  /// POST /animals/{id}/weights — новое измерение веса.
  /// measured_at — дата-время; берём полдень выбранного дня, чтобы день не «съезжал» при переводе в UTC.
  Future<void> addWeight({
    required int animalId,
    required double kg,
    required DateTime date,
    String? note,
  }) => _postOrQueue(SyncKind.weight, '/animals/$animalId/weights', {
    'weight_kg': kg,
    'measured_at': DateTime(
      date.year,
      date.month,
      date.day,
      12,
    ).toUtc().toIso8601String(),
    if (note != null && note.isNotEmpty) 'note': note,
  });

  /// Область по коду КАТО: первые 2 цифры совпадают, остальные нули (например 190000000).
  String? _regionName(String? katoCode, List<Map<String, dynamic>> kato) {
    if (katoCode == null || katoCode.length < 2) return null;
    final prefix = katoCode.substring(0, 2);
    for (final k in kato) {
      final code = k['code'] as String?;
      if (code == null) continue;
      if (code.startsWith(prefix) && RegExp(r'^\d{2}0+$').hasMatch(code))
        return k['name_ru'] as String?;
    }
    return null;
  }

  AnimalDetails _parse(
    Map<String, dynamic> j,
    List<Map<String, dynamic>> kato,
  ) {
    final speciesName = j['species_name'] as String?;
    final species = speciesFromName(speciesName);
    final rawName = (j['name'] as String?)?.trim();
    final tag = j['tag_number'] as String?;
    final inj = j['inj_number'] as String?;

    final vaccinations =
        [
          for (final v in _list(j['vaccinations']))
            VaccinationRecord(
              id: v['id'] as int,
              name: (v['vaccine_name'] as String?) ?? 'Вакцинация',
              plannedAt: _date(v['planned_at']),
              doneAt: _date(v['done_at']),
              status: v['status'] as String?,
              vetId: v['vet_id'] as int?,
              vetName: v['vet_name'] as String?,
              note: v['note'] as String?,
              certificate: v['certificate_num'] as String?,
            ),
        ]..sort(
          (a, b) => (b.doneAt ?? b.plannedAt ?? DateTime(1970)).compareTo(
            a.doneAt ?? a.plannedAt ?? DateTime(1970),
          ),
        );

    final inspections =
        [
          for (final i in _list(j['inspections']))
            InspectionRecord(
              title: (i['title'] as String?) ?? 'Осмотр',
              date: _date(i['inspected_at']),
              result: i['result'] as String?,
              note: i['note'] as String?,
            ),
        ]..sort(
          (a, b) =>
              (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)),
        );

    final weights =
        [
          for (final w in _list(j['weights']))
            WeightRecord(
              kg: (w['weight_kg'] as num).toDouble(),
              measuredAt: _date(w['measured_at']),
            ),
        ]..sort(
          (a, b) => (b.measuredAt ?? DateTime(1970)).compareTo(
            a.measuredAt ?? DateTime(1970),
          ),
        );

    return AnimalDetails(
      id: j['id'] as int,
      name: (rawName != null && rawName.isNotEmpty)
          ? rawName
          : (tag ?? inj ?? 'Без клички'),
      tag: tag,
      inj: inj,
      photoUrl: j['photo_url'] as String?,
      speciesLabel: species == Species.other
          ? (speciesName ?? 'Вид не указан')
          : species.label,
      sex: sexFromGender(j['gender'] as String?),
      breed: (j['breed_name'] as String?) ?? 'порода не указана',
      ageYears: ageYearsFromBirth(j['birth_date'] as String?),
      farmName: j['farm_name'] as String?,
      region: _regionName(j['kato_code'] as String?, kato),
      status: statusFromHealth(
        j['health_status'] as String?,
        j['status'] as String?,
      ),
      lastWeightKg: (j['last_weight_kg'] as num?)?.toDouble(),
      vaccinations: vaccinations,
      inspections: inspections,
      weights: weights,
    );
  }
}
