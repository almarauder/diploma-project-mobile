class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.isRead,
    required this.createdAt,
    this.body,
    this.animalId,
  });

  final int id;
  final String kind;
  final String title;
  final String? body;
  final int? animalId;
  final bool isRead;
  final DateTime createdAt;

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
    id: id,
    kind: kind,
    title: title,
    body: body,
    animalId: animalId,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
  );

  factory NotificationItem.fromJson(Map<String, dynamic> j) {
    return NotificationItem(
      id: j['id'] as int,
      kind: (j['kind'] as String?) ?? '',
      title: (j['title'] as String?) ?? 'Уведомление',
      body: j['body'] as String?,
      animalId: j['animal_id'] as int?,
      isRead: (j['is_read'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((j['created_at'] as String?) ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}
