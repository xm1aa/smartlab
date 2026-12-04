import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../models/user.dart';
import '../services/firebase_service.dart';

// Handles login, signup, logout and the current user's data
class AuthProvider extends ChangeNotifier {
  final FirebaseService _firebaseService;
  int _sessionVersion = 0;
  bool _disposed = false;
  StreamSubscription<User?>? _authSubscription;

  UserModel? _currentUser;
  bool _isAdmin = false;
  bool _isLoading = false;
  bool _initialized = false;
  String? _error;

  UserModel? get currentUser => _currentUser;
  bool get isAdmin => _isAdmin;
  bool get isLoading => _isLoading;
  bool get initialized => _initialized;
  String? get error => _error;
  bool get isAuthenticated => _currentUser != null;

  // Listen to Firebase login changes (app start, login, logout)
  AuthProvider({required FirebaseService firebaseService})
      : _firebaseService = firebaseService {
    try {
      _authSubscription =
          _firebaseService.authStateChanges().listen(_onAuthChanged);
    } catch (e) {
      debugPrint('Auth state unavailable: $e');
      _initialized = true;
    }
  }
  // Runs whenever the Firebase user changes
  Future<void> _onAuthChanged(User? firebaseUser) async {
    final version = ++_sessionVersion;
    if (firebaseUser == null) {
      _currentUser = null;
      _isAdmin = false;
    // A new user logged in, load their profile from Firestore
    } else if (_currentUser?.id != firebaseUser.uid) {
      _currentUser = null;
      _isAdmin = false;
      notifyListeners();
      try {
        final profile = await _firebaseService.getUserData(firebaseUser.uid);
        if (_disposed || version != _sessionVersion) return;
        if (profile != null) {
          _currentUser = profile;
          await _loadAdminStatus();
        }
      } catch (e) {
        debugPrint('Could not restore login: $e');
      }
    }
    if (_disposed || version != _sessionVersion) return;
    _initialized = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionVersion++;
    _authSubscription?.cancel();
    super.dispose();
  }

  // Clean up the error text before showing it
  static String _message(Object e) =>
      e.toString().replaceFirst('Exception: ', '');

  // Check if the current user is an admin
  Future<void> _loadAdminStatus() async {
    final user = _currentUser;
    final isAdmin = user != null && await _firebaseService.isAdmin(user.id);
    if (!_disposed && _currentUser?.id == user?.id) _isAdmin = isAdmin;
  }

  // Helper that runs an action with loading state and error handling.
  // Returns true if it worked
  Future<bool> _run(Future<void> Function() action) async {
    if (_isLoading || _disposed) return false;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (e) {
      if (!_disposed) _error = _message(e);
      return false;
    } finally {
      _isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  // Create a new account
  Future<bool> signup({
    required String email,
    required String username,
    required String password,
    required int age,
  }) {
    return _run(() async {
      _currentUser = await _firebaseService.signUp(
        email: email,
        username: username,
        password: password,
        age: age,
      );
      _isAdmin = false;
    });
  }

  // Log in with email and password
  Future<bool> login({required String email, required String password}) {
    return _run(() async {
      _currentUser =
          await _firebaseService.login(email: email, password: password);
      await _loadAdminStatus();
    });
  }

  Future<void> logout() async {
    await _run(() async {
      await _firebaseService.logout();
      _currentUser = null;
      _isAdmin = false;
    });
  }

  // Send a reset password email
  Future<bool> sendPasswordReset(String email) {
    return _run(() => _firebaseService.sendPasswordReset(email));
  }

  Future<bool> changePassword(
      {required String currentPassword, required String newPassword}) {
    return _run(() => _firebaseService.changePassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        ));
  }

  // Delete the account (needs the password again)
  Future<bool> deleteAccount(String password) {
    return _run(() async {
      await _firebaseService.deleteAccount(password);
      _currentUser = null;
      _isAdmin = false;
    });
  }

  Future<bool> updateUserData(UserModel user) {
    return _run(() async {
      await _firebaseService.updateUserData(user);
      if (!_disposed && _currentUser?.id == user.id) _currentUser = user;
    });
  }

  // Increase the used analyses count after a successful analysis
  Future<void> recordAnalysisUsed() async {
    final user = _currentUser;
    if (user == null) return;
    await _firebaseService.recordAnalysisUsed(user.id);
    if (_disposed || _currentUser?.id != user.id) return;
    _currentUser = _currentUser!.copyWith(analysesUsed: user.analysesUsed + 1);
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
