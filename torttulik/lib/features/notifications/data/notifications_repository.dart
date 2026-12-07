import '../../../core/network/api_client.dart';
import '../domain/notification_item.dart';

class NotificationsRepository {
  final _api = ApiClient.instance;

  /// GET /notifications — последние 100 уведомлений.
  /// TODO: подгрузка следующих страниц через offset.
  Future<List<NotificationItem>> loadAll() async {
    final r = await _api.get('/notifications', query: {'status': 'all', 'limit': '100'});
    final list = r is List ? r.cast<Map<String, dynamic>>() : <Map<String, dynamic>>[];
    return list.map(NotificationItem.fromJson).toList();
  }

  /// POST /notifications/{id}/read
  Future<void> markRead(int id) async {
    await _api.post('/notifications/$id/read');
  }

  /// POST /notifications/read-all
  Future<void> markAllRead() async {
    await _api.post('/notifications/read-all');
  }
}
