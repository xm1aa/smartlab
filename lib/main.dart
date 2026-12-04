import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:firebase_core/firebase_core.dart' hide FirebaseService;
import 'firebase_options.dart';
import 'config/theme.dart';
import 'config/routes.dart';
import 'providers/auth_provider.dart';
import 'providers/test_provider.dart';
import 'services/api_service.dart';
import 'services/firebase_service.dart';

// Entry point of the app
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartupApp());
}

// First widget that runs. It waits for Firebase to start before showing the real app
class StartupApp extends StatefulWidget {
  const StartupApp({super.key});
  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  late Future<FirebaseApp> _startup = _initialize();

  // Connect to Firebase (skip it if it's already connected, e.g. after a hot restart)
  Future<FirebaseApp> _initialize() async {
    if (Firebase.apps.isNotEmpty) return Firebase.app();
    return Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<FirebaseApp>(
        future: _startup,
        builder: (context, snapshot) {
          // Firebase is ready, show the main app
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError) {
            return const MyApp();
          }
          // Still loading or failed: show a spinner, or an error with a retry button
          return MaterialApp(
            title: 'SmartLAB',
            theme: AppTheme.lightTheme,
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: SafeArea(
                  child: Center(
                      child: Padding(
                padding: const EdgeInsets.all(24),
                child: snapshot.hasError
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.cloud_off, size: 48),
                        const SizedBox(height: 16),
                        const Text('SmartLAB could not connect to Firebase.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        const Text(
                            'Check your internet connection and Firebase setup in the README.',
                            textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton(
                            onPressed: () {
                              // try connecting again
                              final retry = _initialize();
                              setState(() {
                                _startup = retry;
                              });
                            },
                            child: const Text('Retry')),
                      ])
                    : const CircularProgressIndicator(),
              ))),
            ),
          );
        },
      );
}

// The main app after Firebase is ready
class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // Create the services and providers once, they live for the whole app
  final _firebase = FirebaseService();
  final _api = ApiService();
  late final AuthProvider _auth = AuthProvider(firebaseService: _firebase);
  late final TestProvider _tests =
      TestProvider(firebaseService: _firebase, apiService: _api);
  late final GoRouter _router = buildRouter(_auth);

  @override
  void initState() {
    super.initState();
    // Whenever the logged in user changes, tell TestProvider so it loads that user's tests
    _auth.addListener(_syncUser);
    _syncUser();
  }

  void _syncUser() => _tests.setUser(_auth.currentUser?.id);

  @override
  void dispose() {
    _auth.removeListener(_syncUser);
    _router.dispose();
    _auth.dispose();
    _tests.dispose();
    _api.dispose();
    super.dispose();
  }

  @override
  // Make the services and providers available to every screen
  Widget build(BuildContext context) => MultiProvider(
        providers: [
          Provider.value(value: _firebase),
          Provider.value(value: _api),
          ChangeNotifierProvider.value(value: _auth),
          ChangeNotifierProvider.value(value: _tests),
        ],
        child: MaterialApp.router(
          title: 'SmartLAB',
          theme: AppTheme.lightTheme,
          routerConfig: _router,
          debugShowCheckedModeBanner: false,
        ),
      );
}
