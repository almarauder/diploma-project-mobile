import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/verify_screen.dart';

// TODO: redirect по токену -> /home, иначе /login
final appRouter = GoRouter(
  initialLocation: '/login',
  routes: [
    // Корень всегда ведёт на вход (позже здесь будет проверка токена)
    GoRoute(path: '/', redirect: (_, __) => '/login'),
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    GoRoute(
      path: '/verify',
      builder: (_, state) => VerifyScreen(phone: state.extra as String? ?? ''),
    ),
    // GoRoute(path: '/home', ...),       // нижняя навигация
    // GoRoute(path: '/animals', ...),
    // GoRoute(path: '/ai-agent', ...),
  ],
);
