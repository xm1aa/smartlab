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

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const StartupApp());
}

class StartupApp extends StatefulWidget {
  const StartupApp({super.key});
  @override
  State<StartupApp> createState() => _StartupAppState();
}

class _StartupAppState extends State<StartupApp> {
  late Future<FirebaseApp> _startup = _initialize();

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
          if (snapshot.connectionState == ConnectionState.done &&
              !snapshot.hasError) {
            return const MyApp();
          }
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

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _firebase = FirebaseService();
  final _api = ApiService();
  late final AuthProvider _auth = AuthProvider(firebaseService: _firebase);
  late final TestProvider _tests =
      TestProvider(firebaseService: _firebase, apiService: _api);
  late final GoRouter _router = buildRouter(_auth);

  @override
  void initState() {
    super.initState();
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
