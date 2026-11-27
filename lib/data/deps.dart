import 'auth_service.dart';
import 'firestore_repository.dart';

// App-wide services. Top-level variables in Dart are created lazily, on first
// use, which is after Firebase.initializeApp() in main().
final authService = AuthService();
final repo = FirestoreRepository();
