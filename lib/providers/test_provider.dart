import 'package:flutter/material.dart';
import '../models/test_entry.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';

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
  int _sessionVersion = 0;
  int _loadVersion = 0;
  bool _disposed = false;

  List<TestEntry> get testEntries => List.unmodifiable(_testEntries);
  bool get isLoading => _isLoading || _isSubmitting;
  String? get error => _error;
  TestEntry? get latestAnalyzed =>
      _testEntries.where((e) => e.analysis != null).firstOrNull;
  void setUser(String? userId) {
    if (_userId == userId) return;
    _userId = userId;
    clear();
  }

  bool _isCurrent(int version) => !_disposed && version == _sessionVersion;

  Future<void> loadTestEntries(String userId) async {
    if (_userId != userId || _disposed) return;
    final session = _sessionVersion;
    final request = ++_loadVersion;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final entries = await _firebaseService.getTestEntries(userId);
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

  void clear() {
    _sessionVersion++;
    _loadVersion++;
    _testEntries = [];
    _isLoading = false;
    _isSubmitting = false;
    _error = null;
    notifyListeners();
  }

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
