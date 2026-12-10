import '../../../core/farm_widgets/farm_filter.dart';
import '../../../core/network/api_client.dart';
import '../../profile/domain/profile_data.dart' show KatoRegion;
import '../domain/farm_list_item.dart';
import '../domain/farm_passport.dart';
import '../domain/pen.dart';

class FarmRepository {
  final _api = ApiClient.instance;

  List<Map<String, dynamic>> _list(dynamic v) {
    final raw = v is List
        ? v
        : (v is Map && v['items'] is List ? v['items'] as List : const []);
    return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  }

  static String? _str(dynamic v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  /// Всё, что нужно для паспортов: хозяйства, животные (всех хозяйств!), справочники.
  Future<_Raw> _fetch() async {
    final r = await Future.wait<dynamic>([
      _api.get('/reference/farms'),
      _api.get(
        '/animals',
        query: {'limit': '200'},
        scoped: false,
      ), // здесь нужны животные всех хозяйств
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
      _api.get('/reference/species').catchError((_) => <dynamic>[]),
      _api.get('/me').catchError((_) => null),
    ]);

    final farms = _list(r[0]);
    if (farms.isEmpty) throw ApiException('У вас пока нет хозяйств.');

    return _Raw(
      farms: farms,
      animals: _list(r[1]),
      kato: _list(r[2]),
      speciesNames: {
        for (final s in _list(r[3]))
          if (_str(s['name_ru'] ?? s['name']) != null)
            s['id']: _str(s['name_ru'] ?? s['name'])!,
      },
      me: r[4] is Map
          ? (r[4] as Map).cast<String, dynamic>()
          : <String, dynamic>{},
    );
  }

  /// Паспорт хозяйства: [farmId] — нужное хозяйство, иначе выбранное сейчас, иначе первое.
  Future<FarmPassport> load({int? farmId}) async {
    final raw = await _fetch();
    final wanted = farmId ?? FarmFilter.selectedId;
    final farm = raw.farms.firstWhere(
      (f) => f['id'] == wanted,
      orElse: () => raw.farms.first,
    );
    return _build(farm, raw);
  }

  /// Паспорта всех хозяйств — для карусели на главной.
  Future<List<FarmPassport>> loadAll() async {
    final raw = await _fetch();
    return [for (final f in raw.farms) _build(f, raw)];
  }

  FarmPassport _build(Map<String, dynamic> farm, _Raw raw) {
    final id = farm['id'] is int ? farm['id'] as int : null;
    final defaultId = raw.farms.first['id'];

    // подсчёт по видам
    final counts = <String, int>{};
    var total = 0;
    for (final a in raw.animals) {
      final fid =
          a['farm_id'] ?? defaultId; // без хозяйства — относим к первому
      if (id != null && '$fid' != '$id') continue; // чужое хозяйство
      final name =
          _str(a['species_name']) ??
          raw.speciesNames[a['species_id']] ??
          'Другое';
      final label = _speciesLabel(name);
      counts[label] = (counts[label] ?? 0) + 1;
      total++;
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(4).toList();
    if (sorted.length > 4) {
      // всё, что не влезло в четыре плитки, — в «Прочие» (заменяет четвёртую)
      final rest = sorted.skip(3).fold<int>(0, (s, e) => s + e.value);
      top
        ..removeLast()
        ..add(MapEntry('Прочие', rest));
    }

    final species = [
      for (final e in top)
        SpeciesShare(
          label: e.key,
          count: e.value,
          percent: total == 0 ? 0 : (e.value * 100 / total).round(),
        ),
    ];

    final typeRaw =
        _str(farm['farm_type']) ??
        _str(farm['type']) ??
        _str(raw.me['farm_type']);
    final kato = _str(farm['kato_code']) ?? _str(raw.me['kato_code']);

    return FarmPassport(
      id: id,
      name: _str(farm['name']) ?? 'Хозяйство',
      total: total,
      species: species,
      typeLabel: _farmType(typeRaw),
      typeCode: FarmType.match(typeRaw)?.code,
      regionName: _regionName(kato, raw.kato),
      katoCode: kato,
      description: _str(farm['description']) ?? _str(farm['address']),
    );
  }

  /// Области и города республиканского значения из справочника КАТО.
  Future<List<KatoRegion>> regions() async {
    final r = await _api.get('/reference/kato');
    final result = <KatoRegion>[];
    for (final e in _list(r)) {
      final code = e['code'];
      final name = e['name_ru'];
      if (code is String &&
          name is String &&
          RegExp(r'^\d{2}0+$').hasMatch(code)) {
        result.add(KatoRegion(code: code, name: name));
      }
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  // Адрес запроса — предположение: проверь в /docs, как называется изменение хозяйства.
  String _path(int id) => '/reference/farms/$id';

  /// PATCH — сохранить изменения хозяйства.
  Future<void> update({
    required int id,
    required String name,
    String? typeCode,
    String? katoCode,
    String? description,
  }) async {
    await _api.patch(
      _path(id),
      body: {
        'name': name,
        if (typeCode != null) 'farm_type': typeCode,
        if (katoCode != null) 'kato_code': katoCode,
        'description': description ?? '',
      },
    );
  }

  /// POST — создать хозяйство (адрес — предположение, как и у PATCH).
  Future<void> create({
    required String name,
    String? typeCode,
    String? katoCode,
    String? description,
  }) async {
    await _api.post(
      '/reference/farms',
      body: {
        'name': name,
        if (typeCode != null) 'farm_type': typeCode,
        if (katoCode != null) 'kato_code': katoCode,
        if (description != null && description.isNotEmpty)
          'description': description,
      },
    );
  }

  /// Список хозяйств для экрана «Места содержания»: тип, регион и число загонов.
  Future<List<FarmListItem>> loadFarms() async {
    final r = await Future.wait<dynamic>([
      _api.get('/reference/farms'),
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
      _api.get('/reference/pens').catchError((_) => <dynamic>[]),
      _api.get('/me').catchError((_) => null),
    ]);

    final kato = _list(r[1]);
    final pens = _list(r[2]);
    final me = r[3] is Map
        ? (r[3] as Map).cast<String, dynamic>()
        : <String, dynamic>{};

    final perFarm = <dynamic, int>{};
    for (final p in pens) {
      perFarm[p['farm_id']] = (perFarm[p['farm_id']] ?? 0) + 1;
    }

    return [
      for (final f in _list(r[0]))
        FarmListItem(
          id: f['id'] is int ? f['id'] as int : null,
          name: _str(f['name']) ?? 'Хозяйство',
          typeLabel: _farmType(
            _str(f['farm_type']) ?? _str(f['type']) ?? _str(me['farm_type']),
          ),
          regionName: _regionName(
            _str(f['kato_code']) ?? _str(me['kato_code']),
            kato,
          ),
          pens: perFarm[f['id']] ?? 0,
        ),
    ];
  }

  /// Загоны хозяйства: из /reference/pens + число животных в каждом (по pen_id у животных).
  Future<List<Pen>> loadPens(int farmId) async {
    final r = await Future.wait<dynamic>([
      _api.get('/reference/pens'),
      _api
          .get('/animals', query: {'limit': '200'}, scoped: false)
          .catchError((_) => <dynamic>[]),
    ]);

    final perPen = <dynamic, int>{};
    for (final a in _list(r[1])) {
      final pid = a['pen_id'];
      if (pid != null) perPen[pid] = (perPen[pid] ?? 0) + 1;
    }

    final result = <Pen>[];
    for (final p in _list(r[0])) {
      if (p['farm_id'] != farmId) continue;
      final cap = p['capacity'] ?? p['max_capacity'];
      result.add(
        Pen(
          id: p['id'] is int ? p['id'] as int : null,
          name: _str(p['name']) ?? 'Загон',
          occupied: perPen[p['id']] ?? 0,
          capacity: cap is num ? cap.toInt() : null,
          description: _str(p['description']) ?? _str(p['address']),
        ),
      );
    }
    result.sort((a, b) => a.name.compareTo(b.name));
    return result;
  }

  // Адреса загонов — предположение (как и у хозяйств): проверь в /docs.
  /// POST — создать загон.
  Future<void> createPen({
    required int farmId,
    required String name,
    int? capacity,
    String? description,
  }) async {
    await _api.post(
      '/reference/pens',
      body: {
        'farm_id': farmId,
        'name': name,
        if (capacity != null) 'capacity': capacity,
        if (description != null && description.isNotEmpty)
          'description': description,
      },
    );
  }

  /// PATCH — изменить загон.
  Future<void> updatePen({
    required int id,
    required String name,
    int? capacity,
    String? description,
  }) async {
    await _api.patch(
      '/reference/pens/$id',
      body: {
        'name': name,
        if (capacity != null) 'capacity': capacity,
        'description': description ?? '',
      },
    );
  }

  /// DELETE — удалить загон.
  Future<void> deletePen(int id) async {
    await _api.delete('/reference/pens/$id');
  }

  /// DELETE — удалить хозяйство.
  Future<void> delete(int id) async {
    await _api.delete(_path(id));
  }

  /// Область по коду КАТО: первые 2 цифры совпадают, остальные нули (например 190000000).
  String? _regionName(String? code, List<Map<String, dynamic>> kato) {
    if (code == null || code.length < 2) return null;
    final prefix = code.substring(0, 2);
    for (final k in kato) {
      final c = k['code'];
      if (c is String &&
          c.startsWith(prefix) &&
          RegExp(r'^\d{2}0+$').hasMatch(c)) {
        return _str(k['name_ru']);
      }
    }
    return null;
  }

  String? _farmType(String? t) {
    if (t == null) return null;
    final l = t.toLowerCase();
    if (l.contains('peasant') || l.contains('farmer') || l.contains('крестьян'))
      return 'Крестьянское хозяйство';
    if (l.contains('individual') || l.contains('person') || l.contains('физ'))
      return 'Физическое лицо';
    if (l.contains('llp') ||
        l.contains('legal') ||
        l.contains('company') ||
        l.contains('тоо'))
      return 'ТОО';
    return t;
  }

  /// Короткое название вида для плитки: «КРС», «Овцы», «Лошади», «Верблюды».
  String _speciesLabel(String raw) {
    final s = raw.toLowerCase();
    bool has(List<String> keys) => keys.any(s.contains);
    if (has([
      'крс',
      'коров',
      'бык',
      'бычок',
      'телён',
      'телен',
      'cattle',
      'cow',
      'bull',
    ]))
      return 'КРС';
    if (has(['овц', 'овец', 'баран', 'sheep'])) return 'Овцы';
    if (has(['лошад', 'жеребц', 'кобыл', 'horse'])) return 'Лошади';
    if (has(['верблюд', 'camel'])) return 'Верблюды';
    if (has(['коз', 'goat'])) return 'Козы';
    return raw[0].toUpperCase() + raw.substring(1);
  }
}

/// Сырые данные для сборки паспортов.
class _Raw {
  const _Raw({
    required this.farms,
    required this.animals,
    required this.kato,
    required this.speciesNames,
    required this.me,
  });

  final List<Map<String, dynamic>> farms;
  final List<Map<String, dynamic>> animals;
  final List<Map<String, dynamic>> kato;
  final Map<dynamic, String> speciesNames;
  final Map<String, dynamic> me;
}
