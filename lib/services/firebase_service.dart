import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user.dart';
import '../models/test_entry.dart';
import '../models/chat_message.dart';

// Everything that talks to Firebase (login + Firestore database)
class FirebaseService {
  FirebaseAuth get _auth => FirebaseAuth.instance;
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // Shortcuts to the collections we use
  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');

  // each user's tests are saved under users/{uid}/testEntries
  CollectionReference<Map<String, dynamic>> _testEntries(String userId) =>
      _users.doc(userId).collection('testEntries');

  // and the chat messages under users/{uid}/chatMessages
  CollectionReference<Map<String, dynamic>> _chatMessages(String userId) =>
      _users.doc(userId).collection('chatMessages');

  // Create the account in Firebase Auth, then save the profile in Firestore
  Future<UserModel?> signUp({
    required String email,
    required String username,
    required String password,
    required int age,
  }) async {
    try {
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = userCredential.user;
      if (user == null) throw Exception('Failed to create user');

      final userModel = UserModel(
        id: user.uid,
        email: email,
        username: username,
        age: age,
        createdAt: DateTime.now(),
      );

      await _users.doc(user.uid).set(userModel.toJson());

      return userModel;
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  // Convert Firebase error codes to friendly messages
  static String _authMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Incorrect email or password.';
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a moment and try again.';
      case 'requires-recent-login':
        return 'Please log out and log in again, then retry.';
      case 'network-request-failed':
        return 'No internet connection.';
      default:
        return e.message ?? 'Something went wrong. Please try again.';
    }
  }

  // Stream that fires when the user logs in or out
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  // Firebase asks for the password again before sensitive actions
  Future<User> _reauthenticate(String password) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('You are not logged in.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: user.email!, password: password),
      );
      return user;
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  // Change the password after confirming the current one
  Future<void> changePassword(
      {required String currentPassword, required String newPassword}) async {
    final user = await _reauthenticate(currentPassword);
    try {
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  // Delete the user's tests, chat and profile, then the account itself
  Future<void> deleteAccount(String password) async {
    final user = await _reauthenticate(password);
    await _deleteDocuments(_testEntries(user.uid));
    await _deleteDocuments(_chatMessages(user.uid));
    await _users.doc(user.uid).delete();
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  // Delete every document in a collection one by one
  Future<void> _deleteDocuments(
    CollectionReference<Map<String, dynamic>> collection,
  ) async {
    final snapshot = await collection.get();
    for (final doc in snapshot.docs) {
      await doc.reference.delete();
    }
  }

  // Log in and load the user's profile
  Future<UserModel?> login({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = userCredential.user;
      if (user == null) throw Exception('Failed to login');

      final data = (await _users.doc(user.uid).get()).data();
      if (data == null) throw Exception('User data not found');
      return UserModel.fromJson(data);
    } on FirebaseAuthException catch (e) {
      throw Exception(_authMessage(e));
    }
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  User? getCurrentUser() {
    return _auth.currentUser;
  }

  // Get the profile of a user from Firestore
  Future<UserModel?> getUserData(String userId) async {
    try {
      final data = (await _users.doc(userId).get()).data();
      return data == null ? null : UserModel.fromJson(data);
    } catch (e) {
      throw Exception('Failed to get user data: $e');
    }
  }

  Future<void> updateUserData(UserModel user) async {
    try {
      await _users.doc(user.id).set(user.toJson());
    } catch (e) {
      throw Exception('Failed to update user data: $e');
    }
  }

  // Add 1 to the number of analyses the user used
  Future<void> recordAnalysisUsed(String userId) async {
    await _users.doc(userId).update({
      'analysesUsed': FieldValue.increment(1),
    });
  }

  // A user is admin if they have a document in the admins collection
  Future<bool> isAdmin(String userId) async {
    try {
      final doc = await _firestore.collection('admins').doc(userId).get();
      return doc.exists;
    } on FirebaseException {
      return false;
    }
  }

  // Admin only: get all users
  Future<List<UserModel>> getAllUsers() async {
    final snapshot = await _users.get();
    return snapshot.docs.map((doc) => UserModel.fromJson(doc.data())).toList();
  }

  // Admin only: get the tests of all users at once
  Future<List<TestEntry>> getAllTestEntries() async {
    final snapshot = await _firestore.collectionGroup('testEntries').get();
    return snapshot.docs.map((doc) => TestEntry.fromJson(doc.data())).toList();
  }

  // Admin only: change how many analyses a user can do
  Future<void> setAnalysisLimit(String userId, int limit) async {
    await _users.doc(userId).update({'analysisLimit': limit});
  }

  Future<void> saveTestEntry(TestEntry entry) async {
    try {
      await _testEntries(entry.userId).doc(entry.id).set(entry.toJson());
    } catch (e) {
      throw Exception('Failed to save test entry: $e');
    }
  }

  // Get the user's tests, newest first
  Future<List<TestEntry>> getTestEntries(String userId) async {
    try {
      final snapshot = await _testEntries(userId)
          .orderBy('createdAt', descending: true)
          .get();

      return snapshot.docs
          .map((doc) => TestEntry.fromJson(doc.data()))
          .toList();
    } catch (e) {
      throw Exception('Failed to get test entries: $e');
    }
  }

  Future<TestEntry?> getTestEntry(String userId, String entryId) async {
    try {
      final data = (await _testEntries(userId).doc(entryId).get()).data();
      return data == null ? null : TestEntry.fromJson(data);
    } catch (e) {
      throw Exception('Failed to get test entry: $e');
    }
  }

  // The last 10 analyzed tests (sent to the chat)
  Future<List<TestEntry>> getRecentAnalyzedTestEntries(String userId) async {
    final entries = await getTestEntries(userId);
    return entries.where((entry) => entry.analysis != null).take(10).toList();
  }

  // Live stream of the chat messages so the screen updates by itself
  Stream<List<ChatMessage>> watchChatMessages(String userId) {
    return _chatMessages(userId)
        .orderBy('createdAt')
        .limitToLast(100)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ChatMessage.fromJson(doc.data()))
            .toList());
  }

  // Save one chat message and return it
  Future<ChatMessage> saveChatMessage({
    required String userId,
    required String role,
    required String content,
  }) async {
    // doc() without an id makes Firestore create a random id
    final reference = _chatMessages(userId).doc();
    final message = ChatMessage(
      id: reference.id,
      role: role,
      content: content,
      createdAt: DateTime.now(),
    );
    await reference.set(message.toJson());
    return message;
  }

  // Last 20 messages, in the right order (oldest first)
  Future<List<ChatMessage>> getRecentChatMessages(String userId) async {
    final snapshot = await _chatMessages(userId)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .get();
    return snapshot.docs.reversed
        .map((doc) => ChatMessage.fromJson(doc.data()))
        .toList();
  }
}
