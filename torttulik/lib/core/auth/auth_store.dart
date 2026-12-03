import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_config.dart';

/// Хранит токены. Роутер слушает его и сам перекидывает на вход/главную.
/// TODO: перед релизом перенести токены в flutter_secure_storage.
class AuthStore extends ChangeNotifier {
  AuthStore._();
  static final instance = AuthStore._();

  static const _kAccess = 'access_token';
  static const _kRefresh = 'refresh_token';

  String? _access;
  String? _refresh;

  /// Имя текущего пользователя (заполняется после загрузки главного экрана).
  String? userName;

  String? get accessToken => _access;
  bool get isLoggedIn => _refresh != null;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _access = p.getString(_kAccess);
    _refresh = p.getString(_kRefresh);
  }

  Future<void> saveTokens({
    required String access,
    required String refresh,
  }) async {
    _access = access;
    _refresh = refresh;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kAccess, access);
    await p.setString(_kRefresh, refresh);
    notifyListeners();
  }

  /// Для выхода нужен refresh-токен (его принимает POST /auth/logout).
  String? get refreshToken => _refresh;

  Future<void> signOut() async {
    _access = null;
    _refresh = null;
    userName = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_kAccess);
    await p.remove(_kRefresh);
    notifyListeners();
  }

  Future<bool>? _refreshing;

  /// Обновляет access-токен. Несколько одновременных вызовов превращаются в один запрос.
  Future<bool> refresh() =>
      _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    final rt = _refresh;
    if (rt == null) return false;
    try {
      final res = await http
          .post(
            Uri.https(apiHost, '/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh_token': rt}),
          )
          .timeout(const Duration(seconds: 60));

      if (res.statusCode == 200) {
        final j =
            jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        await saveTokens(
          access: j['access_token'] as String,
          refresh: j['refresh_token'] as String,
        );
        return true;
      }
      // Сервер отклонил refresh-токен — сессия закончилась, нужен новый вход
      await signOut();
      return false;
    } catch (_) {
      // Нет сети — токены оставляем, попробуем позже
      return false;
    }
  }
}
