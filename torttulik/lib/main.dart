import 'package:flutter/material.dart';

import 'app.dart';
import 'core/auth/auth_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthStore.instance
      .load(); // читаем сохранённые токены до показа первого экрана
  runApp(const TortTulikApp());
}
