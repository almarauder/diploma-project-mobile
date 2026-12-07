import '../../../core/network/api_client.dart';
import '../domain/task_item.dart';

class TasksRepository {
  final _api = ApiClient.instance;

  /// GET /tasks — все задачи пользователя (максимум 200 за запрос).
  /// TODO: подгрузка следующих страниц через offset, когда задач станет больше.
  Future<List<TaskItem>> loadAll() async {
    final r = await _api.get(
      '/tasks',
      query: {'status': 'all', 'limit': '200'},
    );
    final list = r is List
        ? r.cast<Map<String, dynamic>>()
        : <Map<String, dynamic>>[];
    return list.map(TaskItem.fromJson).toList();
  }

  /// POST /tasks/{id}/complete — возвращает обновлённую задачу.
  Future<TaskItem> complete(String id) async {
    final r = await _api.post('/tasks/$id/complete');
    return TaskItem.fromJson(r as Map<String, dynamic>);
  }

  /// GET /reference/pens — названия загонов для поля «Место».
  Future<List<String>> loadPlaces() async {
    final r = await _api.get('/reference/pens');
    final list = r is List
        ? r.cast<Map<String, dynamic>>()
        : <Map<String, dynamic>>[];
    return [for (final p in list) p['name'] as String];
  }

  /// В TaskCreate допустимы только weighing / inspection / treatment / other.
  /// «Вакцинация» пока уходит как treatment — пока в backend нет отдельного вида.
  String _kindToApi(TaskKind k) => switch (k) {
    TaskKind.vaccination => 'treatment',
    TaskKind.inspection => 'inspection',
    TaskKind.weighing => 'weighing',
    TaskKind.treatment => 'treatment',
    TaskKind.other => 'other',
  };

  /// POST /tasks
  Future<TaskItem> create({
    required String title,
    required TaskKind kind,
    required DateTime dueAt,
    String? note,
  }) async {
    final r = await _api.post(
      '/tasks',
      body: {
        'title': title,
        'kind': _kindToApi(kind),
        'due_at': dueAt.toUtc().toIso8601String(),
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
    return TaskItem.fromJson(r as Map<String, dynamic>);
  }
}
