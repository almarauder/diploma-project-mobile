import 'api_config.dart';

/// Ссылка на картинку для Image.network.
///
/// • `https://…` (новые фото из хранилища Supabase) — как есть;
/// • `/uploads/…` (старые фото на сервере) — дописываем адрес сервера;
/// • всё остальное (например, путь к картинке из assets) — пустая строка.
String resolveImageUrl(String? url) {
  final u = url?.trim();
  if (u == null || u.isEmpty) return '';
  if (u.startsWith('http://') || u.startsWith('https://')) return u;
  if (u.startsWith('/')) return 'https://$apiHost$u';
  return '';
}
