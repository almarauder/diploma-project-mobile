import '../../../core/network/api_client.dart';
import '../../../core/utils/date_ru.dart';
import '../../animals/data/animals_repository.dart';
import '../../animals/domain/animal.dart';
import '../domain/home_data.dart';

class _Group {
  _Group(this.name, this.when);

  final String name;
  final DateTime? when;
  final animalIds = <String>[];
}

String _headsWord(int n) {
  final mod10 = n % 10;
  final mod100 = n % 100;
  if (mod10 == 1 && mod100 != 11) return 'голова';
  if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'головы';
  return 'голов';
}

class HomeRepository {
  final _api = ApiClient.instance;
  final _animalsRepo = AnimalsRepository();

  Future<HomeData> load() async {
    final r = await Future.wait<dynamic>([
      _animalsRepo.load(),
      _api.get('/reference/farms'),
      _api.get('/reference/kato').catchError((_) => <dynamic>[]),
      _api
          .get('/vet/vaccinations', query: {'status': 'planned'})
          .catchError((_) => <dynamic>[]),
    ]);

    List<Map<String, dynamic>> list(dynamic v) =>
        (v as List).cast<Map<String, dynamic>>();

    final animals = (r[0] as AnimalsData).animals;
    final farms = list(r[1]);
    final kato = list(r[2]);
    final vaccinations = list(r[3]);

    // TODO: когда появится вход — брать хозяйство текущего пользователя, а не первое
    final farm = farms.isEmpty ? null : farms.first;

    // ── Виды ──
    final counts = <Species, int>{};
    for (final a in animals) {
      counts[a.species] = (counts[a.species] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final bySpecies = {for (final e in sorted.take(4)) e.key.label: e.value};

    // ── Здоровье ──
    final needCheck = animals
        .where((a) => a.status != AnimalStatus.healthy)
        .length;

    return HomeData(
      farmName: (farm?['name'] as String?) ?? 'Моё хозяйство',
      region: _regionName(farm?['kato_code'] as String?, kato),
      total: animals.length,
      bySpecies: bySpecies,
      healthy: animals.length - needCheck,
      needCheck: needCheck,
      tasks: _tasks(vaccinations, animals),
      syncedAt: DateTime.now(),
    );
  }

  /// Область по коду КАТО: первые 2 цифры совпадают, остальные нули (например 110000000).
  String? _regionName(String? katoCode, List<Map<String, dynamic>> kato) {
    if (katoCode == null || katoCode.length < 2) return null;
    final prefix = katoCode.substring(0, 2);
    for (final k in kato) {
      final code = k['code'] as String;
      if (code.startsWith(prefix) && RegExp(r'^\d{2}0+$').hasMatch(code))
        return k['name_ru'] as String;
    }
    return null;
  }

  /// Запланированные вакцинации, сгруппированные по вакцине и дню.
  List<HomeTask> _tasks(
    List<Map<String, dynamic>> vaccinations,
    List<Animal> animals,
  ) {
    final byId = {for (final a in animals) a.id: a};
    final now = DateTime.now();

    final groups = <String, _Group>{};
    for (final v in vaccinations) {
      final when = DateTime.tryParse(
        (v['planned_at'] as String?) ?? '',
      )?.toLocal();
      final name = (v['vaccine_name'] as String?) ?? 'Вакцинация';
      final day = when == null
          ? 'none'
          : '${when.year}-${when.month}-${when.day}';
      groups
          .putIfAbsent('$name|$day', () => _Group(name, when))
          .animalIds
          .add('${v['animal_id']}');
    }

    final ordered = groups.values.toList()
      ..sort((a, b) {
        if (a.when == null && b.when == null) return 0;
        if (a.when == null) return 1;
        if (b.when == null) return -1;
        return a.when!.compareTo(b.when!);
      });

    return [
      for (final g in ordered.take(2))
        () {
          final w = g.when;
          final today =
              w != null &&
              w.year == now.year &&
              w.month == now.month &&
              w.day == now.day;

          var time = 'Дата не назначена';
          if (w != null) {
            final hh = w.hour.toString().padLeft(2, '0');
            final mm = w.minute.toString().padLeft(2, '0');
            final day = today ? 'Сегодня' : formatDayMonthRu(w);
            time = (w.hour == 0 && w.minute == 0) ? day : '$day, $hh:$mm';
          }

          final bySp = <String, int>{};
          for (final id in g.animalIds) {
            final a = byId[id];
            if (a != null)
              bySp[a.species.label] = (bySp[a.species.label] ?? 0) + 1;
          }
          final summary = bySp.entries
              .map((e) => '${e.key} ${e.value}')
              .join(', ');
          final n = g.animalIds.length;

          return HomeTask(
            title: 'Вакцинация: ${g.name}',
            subtitle: summary.isEmpty ? time : '$time · $summary',
            chip: today ? 'Сегодня' : '$n ${_headsWord(n)}',
            today: today,
          );
        }(),
    ];
  }
}
