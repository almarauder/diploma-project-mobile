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
}
