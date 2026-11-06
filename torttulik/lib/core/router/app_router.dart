import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/login_screen.dart';

// TODO: redirect по токену -> /home, иначе /login
final appRouter = GoRouter(
  initialLocation: '/login',
  routes: [
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    // GoRoute(path: '/verify', ...),
    // GoRoute(path: '/home', ...),       // нижняя навигация
    // GoRoute(path: '/animals', ...),
    // GoRoute(path: '/ai-agent', ...),
  ],
);
