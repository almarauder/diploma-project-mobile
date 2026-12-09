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

  /// Паспорт хозяйства: [farmId] — нужное хозяйство, иначе первое из списка.
  Future<FarmPassport> load({int? farmId}) async {
    final r = await Future.wait<dynamic>([
      _api.get('/reference/farms'),
      _api.get('/animals', query: {'limit': '200'}),
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
      _api.get('/reference/species').catchError((_) => <dynamic>[]),
      _api.get('/me').catchError((_) => null),
    ]);

    final farms = _list(r[0]);
    if (farms.isEmpty) throw ApiException('У вас пока нет хозяйств.');
    final farm = farms.firstWhere(
      (f) => f['id'] == farmId,
      orElse: () => farms.first,
    );
    final id = farm['id'] is int ? farm['id'] as int : null;

    final me = r[4] is Map
        ? (r[4] as Map).cast<String, dynamic>()
        : <String, dynamic>{};

    // id вида → название (если в списке животных пришёл только species_id)
    final speciesNames = <dynamic, String>{
      for (final s in _list(r[3]))
        if (_str(s['name_ru'] ?? s['name']) != null)
          s['id']: _str(s['name_ru'] ?? s['name'])!,
    };

    // подсчёт по видам
    final counts = <String, int>{};
    var total = 0;
    for (final a in _list(r[1])) {
      final fid = a['farm_id'];
      if (id != null && fid is int && fid != id) continue; // чужое хозяйство
      final raw =
          _str(a['species_name']) ?? speciesNames[a['species_id']] ?? 'Другое';
      final label = _speciesLabel(raw);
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

    final kato = _str(farm['kato_code']) ?? _str(me['kato_code']);

    return FarmPassport(
      id: id,
      name: _str(farm['name']) ?? 'Хозяйство',
      total: total,
      species: species,
      typeLabel: _farmType(
        _str(farm['farm_type']) ?? _str(farm['type']) ?? _str(me['farm_type']),
      ),
      typeCode: FarmType.match(
        _str(farm['farm_type']) ?? _str(farm['type']) ?? _str(me['farm_type']),
      )?.code,
      regionName: _regionName(kato, _list(r[2])),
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
          .get('/animals', query: {'limit': '200'})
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
