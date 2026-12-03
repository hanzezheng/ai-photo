import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/compose/compose_page.dart';
import '../../features/editor/editor_page.dart';
import '../../features/home/home_page.dart';
import '../../features/picker/picker_page.dart';
import '../../features/profile/profile_pages.dart';
import '../../features/shell/main_shell.dart';
import '../../features/templates/templates_page.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/home',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => MainShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, __) => const HomePage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/templates', builder: (_, __) => const TemplatesPage())]),
          StatefulShellBranch(routes: [GoRoute(path: '/profile', builder: (_, __) => const ProfilePage())]),
        ],
      ),
      GoRoute(path: '/picker', builder: (_, __) => const PickerPage()),
      GoRoute(path: '/compose', builder: (_, __) => const ComposePage()),
      GoRoute(path: '/editor', builder: (_, __) => const EditorPage()),
      GoRoute(path: '/works', builder: (_, __) => const WorksPage()),
      GoRoute(path: '/favorites', builder: (_, __) => const FavoritesPage()),
      GoRoute(path: '/history', builder: (_, __) => const HistoryPage()),
      GoRoute(path: '/membership', builder: (_, __) => const MembershipPage()),
      GoRoute(path: '/settings', builder: (_, __) => const SettingsPage()),
    ],
  );
});
