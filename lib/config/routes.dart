import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/test_entry.dart';
import '../providers/auth_provider.dart';
import '../screens/admin_screen.dart';
import '../screens/dietary_screen.dart';
import '../screens/history_screen.dart';
import '../screens/home_screen.dart';
import '../screens/login_screen.dart';
import '../screens/new_test_screen.dart';
import '../screens/profile_screen.dart';
import '../screens/test_results_screen.dart';
import '../screens/chat_screen.dart';

// All the app pages (routes) and where each path goes
GoRouter buildRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: '/',
    // re-check the redirect every time the login state changes
    refreshListenable: auth,
    // Decides where the user is allowed to go
    redirect: (context, state) {
      final location = state.matchedLocation;
      // Auth not checked yet, stay on the loading page
      if (!auth.initialized) return location == '/' ? null : '/';
      // Not logged in, send to the login page
      if (!auth.isAuthenticated) return location == '/login' ? null : '/login';
      // Only admins can open the admin page
      if (location == '/home/admin' && !auth.isAdmin) return '/home';
      // Already logged in, skip loading/login and go home
      if (location == '/' || location == '/login') return '/home';
      return null;
    },
    routes: [
      // Loading page shown while we check if the user is logged in
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const HomeScreen(),
        // Pages inside home: /home/new-test, /home/history ...
        routes: [
          GoRoute(
            path: 'new-test',
            name: 'newTest',
            builder: (context, state) => const NewTestScreen(),
          ),
          GoRoute(
            path: 'results/:testId',
            name: 'testResults',
            // The test can be passed directly (extra) so we don't need to reload it
            builder: (context, state) {
              final extra = state.extra;
              return TestResultsScreen(
                testId: state.pathParameters['testId'],
                entry: extra is TestEntry ? extra : null,
              );
            },
          ),
          GoRoute(
            path: 'history',
            name: 'history',
            builder: (context, state) => const HistoryScreen(),
          ),
          GoRoute(
            path: 'profile',
            name: 'profile',
            builder: (context, state) => const ProfileScreen(),
          ),
          GoRoute(
            path: 'dietary',
            name: 'dietary',
            builder: (context, state) {
              final extra = state.extra;
              return DietaryRecommendationsScreen(
                  entry: extra is TestEntry ? extra : null);
            },
          ),
          GoRoute(
            path: 'chat',
            name: 'chat',
            builder: (context, state) => const ChatScreen(),
          ),
          GoRoute(
            path: 'admin',
            name: 'admin',
            builder: (context, state) => const AdminScreen(),
          ),
        ],
      ),
    ],
  );
}
