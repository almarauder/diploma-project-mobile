import 'package:torttulik/core/farm_widgets/farm_filter.dart';

import '../../../core/network/api_client.dart';
import '../../../core/sync/sync_queue.dart';
import '../domain/animal.dart';

class RefItem {
  const RefItem(this.id, this.name, {this.speciesId});

  final int id;
  final String name;
  final int? speciesId; // для пород — к какому виду относится
}

/// Справочники для формы + данные текущего пользователя.
class FormRefs {
  const FormRefs({
    required this.species,
    required this.breeds,
    this.farmId,
    this.ownerId,
    this.katoCode,
  });

  final List<RefItem> species;
  final List<RefItem> breeds;
  final int? farmId;
  final int? ownerId; // id самого пользователя
  final String? katoCode;
}

class AnimalFormRepository {
  final _api = ApiClient.instance;
  FormRefs? _refs;

  /// id животного, созданного последним вызовом [create] (нужен, чтобы привязать фото).
  int? lastCreatedId;

  /// true — связи не было, животное сохранено на телефоне и уйдёт на сервер позже.
  bool lastQueued = false;

  List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];

  Future<FormRefs> loadRefs() async {
    final r = await Future.wait<dynamic>([
      _api.get('/reference/species'),
      _api.get('/reference/breeds'),
      _api.get('/me').catchError((_) => null),
    ]);

    // Владелец — сам пользователь (id из /me)
    final me = r[2];
    final ownerId = me is Map ? int.tryParse('${me['id']}') : null;

    // Хозяйства именно этого пользователя
    final farmsRaw = await _api
        .get(
          '/reference/farms',
          query: ownerId == null ? null : {'owner_id': '$ownerId'},
        )
        .catchError((_) => <dynamic>[]);
    final farms = _list(farmsRaw);
    // новое животное записываем в выбранное сейчас хозяйство
    final farm = farms.isEmpty
        ? null
        : farms.firstWhere(
            (f) => f['id'] == FarmFilter.selectedId,
            orElse: () => farms.first,
          );

    _refs = FormRefs(
      species: [
        for (final s in _list(r[0]))
          RefItem(s['id'] as int, s['name_ru'] as String),
      ],
      breeds: [
        for (final b in _list(r[1]))
          RefItem(
            b['id'] as int,
            b['name_ru'] as String,
            speciesId: b['species_id'] as int,
          ),
      ],
      farmId: farm?['id'] as int?,
      ownerId: ownerId ?? farm?['owner_id'] as int?,
      katoCode: farm?['kato_code'] as String?,
    );
    return _refs!;
  }

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// POST /animals (+ POST /animals/{id}/weights, если указан вес).
  /// Возвращает false, если животное создано, а вес сохранить не удалось.
  Future<bool> create({
    required String tag,
    String? name,
    required int speciesId,
    int? breedId,
    Sex? sex,
    DateTime? birthDate,
    required bool healthy,
    double? weightKg,
    int? farmId,
    int? ownerId,
    int? penId,
  }) async {
    final body = <String, dynamic>{
      'tag_number': tag,
      if (name != null && name.isNotEmpty) 'name': name,
      'species_id': speciesId,
      if (breedId != null) 'breed_id': breedId,
      if (sex != null) 'gender': sex == Sex.male ? 'M' : 'F',
      if (birthDate != null) 'birth_date': _ymd(birthDate),
      'health_status': healthy ? 'HEALTHY' : 'SICK',
      'status': 'ACTIVE',
      'identification_date': _ymd(DateTime.now()),
      if (farmId != null) 'farm_id': farmId,
      if (ownerId != null) 'owner_id': ownerId,
      if (penId != null) 'pen_id': penId,
      if (_refs?.katoCode != null) 'kato_code': _refs!.katoCode,
    };

    lastCreatedId = null;
    lastQueued = false;

    final Map<String, dynamic> created;
    try {
      created = await _api.post('/animals', body: body) as Map<String, dynamic>;
    } on ApiException catch (e) {
      if (e.statusCode != null)
        rethrow; // сервер ответил отказом — это настоящая ошибка

      // Нет интернета: сохраняем на телефоне. Отрицательный id — признак «ещё не на сервере».
      final tempId = -DateTime.now().microsecondsSinceEpoch;
      await SyncQueue.instance.enqueue(
        SyncKind.animal,
        '/animals',
        body,
        meta: {
          'temp_id': tempId,
          if (weightKg != null) 'weight_kg': weightKg,
          if (weightKg != null)
            'measured_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      lastCreatedId = tempId;
      lastQueued = true;
      return true;
    }
    lastCreatedId = created['id'] is int ? created['id'] as int : null;
    if (weightKg == null) return true;

    try {
      await _api.post(
        '/animals/${created['id']}/weights',
        body: {
          'weight_kg': weightKg,
          'measured_at': DateTime.now().toUtc().toIso8601String(),
        },
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}
