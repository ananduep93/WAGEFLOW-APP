import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/app_user.dart';

class AuthService {
  final FirebaseAuth _auth;
  AuthService({FirebaseFirestore? store, FirebaseAuth? auth})
      : _firestore = store ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;
  // Use the singleton instance for GoogleSignIn v7.0.0+
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  final FirebaseFirestore _firestore;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  // Get user profile from Firestore
  Future<AppUser?> getUserProfile(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        return AppUser.fromMap(doc.data()!);
      }
      return null;
    } catch (e) {
      debugPrint("Get User Profile Error: $e");
      rethrow;
    }
  }

  // Create user profile in Firestore
  Future<void> createUserProfile(AppUser user) async {
    try {
      await _firestore.collection('users').doc(user.uid).set(user.toMap());
    } catch (e) {
      debugPrint("Create User Profile Error: $e");
      rethrow;
    }
  }

  Future<UserCredential?> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      UserCredential result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Update display name
      await result.user?.updateDisplayName(name);

      return result;
    } catch (e) {
      debugPrint("Sign Up Error: $e");
      rethrow;
    }
  }

  Future<UserCredential?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      return await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } catch (e) {
      debugPrint("Sign In Error: $e");
      rethrow;
    }
  }

  Future<UserCredential?> signInWithGoogle() async {
    try {
      // Trigger the Google Authentication flow
      // Note: In v7.x, authenticate() is the standard method for authentication
      final googleUser = await _googleSignIn.authenticate();

      // Obtain the auth details from the request
      // In v7.x, .authentication is a synchronous getter, not a Future
      final GoogleSignInAuthentication googleAuth = googleUser.authentication;

      // Create a new credential for Firebase
      // For basic auth, only the idToken is required.
      // accessToken is now managed via authorizationClient if needed.
      final AuthCredential credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      // Once signed in, return the UserCredential
      return await _auth.signInWithCredential(credential);
    } catch (e) {
      debugPrint("Google Sign In Error: $e");
      rethrow;
    }
  }

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  bool get usesPassword =>
      currentUser?.providerData.any((p) => p.providerId == 'password') ?? false;

  Future<void> deleteAccount() async {
    final user = currentUser;
    if (user == null) throw StateError('Sign in again.');
    final uid = user.uid;
    final profile = _firestore.collection('users').doc(uid);
    final snapshot = await profile.get(const GetOptions(source: Source.server));
    if (!snapshot.exists) {
      throw StateError('Profile unavailable. Retry when online.');
    }
    if (snapshot.data()?['role'] == 'owner') {
      final expenses = _firestore
          .collection('material_expenses')
          .doc(uid)
          .collection('items');
      final queries = <Query<Map<String, dynamic>>>[
        expenses,
        for (final name in [
          'advance_requests',
          'payments',
          'attendance',
          'projects',
          'workers'
        ])
          _firestore.collection(name).where('businessId', isEqualTo: uid),
      ];
      for (final records in queries) {
        final query = records.limit(400);
        while (true) {
          final docs =
              (await query.get(const GetOptions(source: Source.server))).docs;
          if (docs.isEmpty) break;
          final batch = _firestore.batch();
          for (final doc in docs) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      }
      await _firestore.collection('business').doc(uid).delete();
    }
    await profile.delete();
    try {
      await user.delete();
    } catch (_) {
      if (currentUser?.uid == uid) await profile.set(snapshot.data()!);
      rethrow;
    }
  }

  Future<void> verifyIdentity(String password) async {
    final user = currentUser;
    if (user == null) throw StateError('Sign in again.');
    final AuthCredential credential;
    if (usesPassword) {
      credential =
          EmailAuthProvider.credential(email: user.email!, password: password);
    } else {
      final account = await _googleSignIn.authenticate();
      credential = GoogleAuthProvider.credential(
          idToken: account.authentication.idToken);
    }
    await user.reauthenticateWithCredential(credential);
  }

  Future<void> signOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (e) {
      debugPrint("Google Sign Out Error: $e");
    }
    await _auth.signOut();
  }
}
