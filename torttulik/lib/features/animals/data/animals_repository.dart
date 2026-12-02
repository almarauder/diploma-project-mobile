import '../../../core/network/api_client.dart';
import '../domain/animal.dart';
import 'animal_mapper.dart';

class AnimalsData {
  const AnimalsData({required this.animals, required this.pens});

  final List<Animal> animals;
  final List<String> pens; // загоны, в которых есть животные
}

class AnimalsRepository {
  final _api = ApiClient.instance;

  /// Загружает животных и справочники одним пакетом запросов.
  Future<AnimalsData> load() async {
    final results = await Future.wait<dynamic>([
      _api.get('/animals', query: {'limit': '500'}),
      _api.get('/reference/species'),
      _api.get('/reference/breeds'),
      _api.get('/reference/pens'),
      // Если вакцинации не загрузились — просто считаем, что запланированных нет
      _api.get('/vet/vaccinations', query: {'status': 'planned'}).catchError((_) => <dynamic>[]),
    ]);

    List<Map<String, dynamic>> list(dynamic v) => (v as List).cast<Map<String, dynamic>>();

    final speciesNames = {for (final s in list(results[1])) s['id'] as int: s['name_ru'] as String};
    final breedNames = {for (final b in list(results[2])) b['id'] as int: b['name_ru'] as String};
    final penNames = {for (final p in list(results[3])) p['id'] as int: p['name'] as String};
    final planned = {for (final v in list(results[4])) v['animal_id'] as int};

    final animals = [
      for (final j in list(results[0]))
        animalFromJson(
          j,
          speciesNames: speciesNames,
          breedNames: breedNames,
          penNames: penNames,
          plannedVaccinationAnimalIds: planned,
        ),
    ];

    final pens = {for (final a in animals) if (a.pen != null) a.pen!}.toList()..sort();
    return AnimalsData(animals: animals, pens: pens);
  }
}
