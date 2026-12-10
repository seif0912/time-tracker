import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:time_tracker/features/tasks/presentation/tasks_screen.dart';
import '../../features/tasks/presentation/task_details_screen.dart';
import '../../features/authentication/data/auth_providers.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/signup_screen.dart';
import '../../features/tasks/presentation/archived_tasks_screen.dart';
import '../../features/timer/presentation/history_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/subscription/upgrade_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../testing_screens/background_testing_screen.dart';
import '../../features/tasks/presentation/create_task_screen.dart';
import '../../features/tasks/presentation/edit_task_screen.dart';
import '../presentation/main_navigation_shell.dart';
import '../../features/tasks/presentation/search_tasks_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateChangesProvider);

  return GoRouter(
    initialLocation: '/login',

    redirect: (context, state) {
      if (authState.isLoading) {
        return null;
      }

      final isAuthenticated = authState.hasValue && authState.value != null;

      final isOnAuthPage =
          state.matchedLocation == '/login' ||
          state.matchedLocation == '/signup';

      if (!isAuthenticated && !isOnAuthPage) {
        return '/login';
      }

      if (isAuthenticated && isOnAuthPage) {
        return '/home';
      }

      return null;
    },

    routes: [
      // Authentication
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignupScreen(),
      ),

      // Main navigation shell
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainNavigationShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (context, state) => const TasksScreen(),
                routes: [
                  GoRoute(
                    path: 'create',
                    // builder: (context, state) => const CreateTaskScreen(),
                    builder: (context, state) => const CreateTaskScreen(),
                  ),
                  GoRoute(
                    path: 'search',
                    builder: (context, state) => const SearchTasksScreen(),
                  ),
                  GoRoute(
                    path: ':taskId',
                    builder: (context, state) {
                      final taskId = int.tryParse(
                        state.pathParameters['taskId'] ?? '',
                      );

                      if (taskId == null) {
                        return const MainTabPage(title: 'Invalid task');
                      }

                      return TaskDetailsScreen(taskId: taskId);
                    },
                  ),
                  GoRoute(
                    path: 'edit/:taskId',
                    builder: (context, state) {
                      final taskId = int.tryParse(
                        state.pathParameters['taskId'] ?? '',
                      );

                      if (taskId == null) {
                        return const MainTabPage(title: 'Invalid task');
                      }

                      return EditTaskScreen(taskId: taskId);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/projects',
                builder: (context, state) =>
                    const MainTabPage(title: 'Projects'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/insights',
                builder: (context, state) =>
                    const MainTabPage(title: 'Insights'),
              ),
            ],
          ),
        ],
      ),

      // Secondary screens
      GoRoute(
        path: '/upgrade',
        builder: (context, state) => const UpgradeScreen(),
      ),
      GoRoute(
        path: '/archived-tasks',
        builder: (context, state) => const ArchivedTasksScreen(),
      ),
      GoRoute(
        path: '/history',
        builder: (context, state) => const HistoryScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/background-testing',
        builder: (context, state) => const BackgroundTestingScreen(),
      ),
    ],
  );
});
