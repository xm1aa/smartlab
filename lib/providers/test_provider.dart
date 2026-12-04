import 'package:flutter/material.dart';
import '../models/test_entry.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';

// Keeps the user's tests in memory and handles loading and analyzing them
class TestProvider extends ChangeNotifier {
  TestProvider(
      {required FirebaseService firebaseService,
      required ApiService apiService})
      : _firebaseService = firebaseService,
        _apiService = apiService;

  final FirebaseService _firebaseService;
  final ApiService _apiService;
  List<TestEntry> _testEntries = [];
  String? _userId;
  bool _isLoading = false;
  bool _isSubmitting = false;
  String? _error;
  // These version numbers help us ignore old results if the user logs out
  int _sessionVersion = 0;
  // or reloads while a request is still running
  int _loadVersion = 0;
  bool _disposed = false;

  List<TestEntry> get testEntries => List.unmodifiable(_testEntries);
  bool get isLoading => _isLoading || _isSubmitting;
  String? get error => _error;
  // The newest test that has an analysis (used on the home screen)
  TestEntry? get latestAnalyzed =>
      _testEntries.where((e) => e.analysis != null).firstOrNull;
  // Called when the logged in user changes
  void setUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;
    clear();
  }

  // Checks that the result still belongs to the current session
  bool _isCurrent(int version) => !_disposed && version == _sessionVersion;

  // Load all tests of the user from Firestore
  Future<void> loadTestEntries(String userId) async {
    if (_userId != userId || _disposed) return;
    final session = _sessionVersion;
    final request = ++_loadVersion;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final entries = await _firebaseService.getTestEntries(userId);
      // ignore the result if something changed while we were waiting
      if (!_isCurrent(session) || request != _loadVersion) return;
      _testEntries = entries;
    } catch (e) {
      if (!_isCurrent(session) || request != _loadVersion) return;
      _error = 'Could not load your tests. Check your connection and retry.';
    }
    if (!_isCurrent(session) || request != _loadVersion) return;
    _isLoading = false;
    notifyListeners();
  }

  // Reset everything (used on logout or user change)
  void clear() {
    _sessionVersion++;
    _loadVersion++;
    _testEntries = [];
    _isLoading = false;
    _isSubmitting = false;
    _error = null;
    notifyListeners();
  }

  // Send the files/values to the server for analysis, then save the test in Firestore.
  // Returns the new test id, or null if it failed
  Future<String?> analyzeAndSave({
    required String userId,
    required String testName,
    required String description,
    required List<AnalysisFile> files,
    required List<TypedValue> typedValues,
  }) async {
    if (_isSubmitting || _userId != userId || _disposed) return null;
    final session = _sessionVersion;
    _isSubmitting = true;
    _error = null;
    notifyListeners();
    // use the current time as a unique id for the test
    final entryId = DateTime.now().microsecondsSinceEpoch.toString();
    try {
      final result = await _apiService.analyze(
        testEntryId: entryId,
        testName: testName,
        description: description,
        files: files,
        typedValues: typedValues,
      );
      if (!_isCurrent(session)) return null;
      // Build the test entry from the server result
      final entry = TestEntry(
        id: entryId,
        userId: userId,
        testName: testName,
        description: description.isEmpty ? null : description,
        values: result.values,
        attachmentUrls: const [],
        createdAt: DateTime.now(),
        isAnalyzed: true,
        analysis: result.analysis,
      );
      await _firebaseService.saveTestEntry(entry);
      if (!_isCurrent(session)) return null;
      _loadVersion++;
      _isLoading = false;
      // add the new test at the top of the list
      _testEntries = [entry, ..._testEntries];
      return entryId;
    } catch (e) {
      if (_isCurrent(session)) {
        _error = e.toString().replaceFirst('Exception: ', '');
      }
      return null;
    } finally {
      if (_isCurrent(session)) {
        _isSubmitting = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sessionVersion++;
    super.dispose();
  }
}
