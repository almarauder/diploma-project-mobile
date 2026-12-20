import 'package:go_router/go_router.dart';
import 'package:torttulik/features/animals/presentation/animal_edit_screen.dart';
import 'package:torttulik/features/farm/domain/farm_list_item.dart';
import 'package:torttulik/features/farm/domain/farm_passport.dart';
import 'package:torttulik/features/farm/presentation/farm_edit_screen.dart';
import 'package:torttulik/features/farm/presentation/farm_passport_screen.dart';
import 'package:torttulik/features/farm/presentation/pen_form_screen.dart';
import 'package:torttulik/features/farm/presentation/pens_screen.dart';
import 'package:torttulik/features/farm/presentation/places_screen.dart';
import 'package:torttulik/features/profile/domain/profile_data.dart';
import 'package:torttulik/features/profile/presentation/edit_profile_screen.dart';
import 'package:torttulik/features/sync/presentation/sync_screen.dart';

import '../../features/ai_agent/presentation/ai_agent_screen.dart';
import '../../features/animals/domain/animal_filters.dart';
import '../../features/animals/presentation/animal_details_screen.dart';
import '../../features/animals/presentation/animal_filters_screen.dart';
import '../../features/animals/presentation/animal_form_screen.dart';
import '../../features/animals/presentation/animals_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/verify_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/scanner/presentation/scan_screen.dart';
import '../../features/tasks/presentation/task_form_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../auth/auth_store.dart';
import '../navigation/main_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/login',
  // Роутер слушает AuthStore: вошли — открывается главная, токен пропал — экран входа
  refreshListenable: AuthStore.instance,
  redirect: (context, state) {
    final loggedIn = AuthStore.instance.isLoggedIn;
    final loc = state.matchedLocation;
    final isAuthRoute =
        loc == '/login' || loc == '/verify' || loc == '/register';

    if (!loggedIn && !isAuthRoute) return '/login';
    if (loggedIn && (isAuthRoute || loc == '/')) return '/home';
    return null;
  },
  routes: [
    GoRoute(path: '/', redirect: (_, __) => '/login'),
    GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
    GoRoute(
      path: '/verify',
      builder: (_, state) => VerifyScreen(phone: state.extra as String? ?? ''),
    ),
    GoRoute(
      path: '/register',
      builder: (_, state) =>
          RegisterScreen(registrationToken: state.extra as String? ?? ''),
    ),

    // Полноэкранные страницы без нижней навигации
    GoRoute(
      path: '/animal-filters',
      builder: (_, state) => AnimalFiltersScreen(
        args:
            state.extra as AnimalFiltersArgs? ??
            const AnimalFiltersArgs(
              initial: AnimalFilters(),
              animals: [],
              pens: [],
            ),
      ),
    ),

    GoRoute(
      path: '/profile-edit',
      builder: (_, state) =>
          EditProfileScreen(data: state.extra as ProfileData),
    ),

    GoRoute(path: '/sync', builder: (_, __) => const SyncScreen()),

    GoRoute(
      path: '/farm',
      builder: (_, state) => FarmPassportScreen(farmId: state.extra as int?),
    ),

    GoRoute(path: '/places', builder: (_, __) => const PlacesScreen()),
    GoRoute(
      path: '/farm-edit',
      builder: (_, state) => FarmEditScreen(farm: state.extra as FarmPassport?),
    ),

    GoRoute(
      path: '/farm-pens',
      builder: (_, state) => PensScreen(farm: state.extra as FarmListItem),
    ),

    GoRoute(
      path: '/pen-form',
      builder: (_, state) => PenFormScreen(args: state.extra as PenFormArgs),
    ),

    // Основное приложение с нижней навигацией (5 вкладок)
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => MainShell(navigationShell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              builder: (_, __) => const HomeScreen(),
              routes: [
                GoRoute(
                  path: 'tasks',
                  builder: (_, __) => const TasksScreen(),
                  routes: [
                    GoRoute(
                      path: 'new',
                      builder: (_, __) => const TaskFormScreen(),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'notifications',
                  builder: (_, __) => const NotificationsScreen(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/animals',
              builder: (_, __) => const AnimalsScreen(),
              routes: [
                // ВАЖНО: 'new' должен стоять выше ':id', иначе «new» примется за номер животного
                GoRoute(
                  path: 'new',
                  builder: (_, __) => const AnimalFormScreen(),
                ),
                GoRoute(
                  path: ':id',
                  builder: (_, state) => AnimalDetailsScreen(
                    animalId:
                        int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                  ),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      builder: (_, state) => AnimalEditScreen(
                        animalId:
                            int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/scan',
              builder: (_, __) => const ScanScreen(),
              routes: [
                // карточка найденного животного открывается внутри вкладки «Штрихкод»
                GoRoute(
                  path: 'animal/:id',
                  builder: (_, state) => AnimalDetailsScreen(
                    animalId:
                        int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                  ),
                  routes: [
                    GoRoute(
                      path: 'edit',
                      builder: (_, state) => AnimalEditScreen(
                        animalId:
                            int.tryParse(state.pathParameters['id'] ?? '') ?? 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/ai-agent',
              builder: (_, __) => const AiAgentScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/profile',
              builder: (_, __) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
