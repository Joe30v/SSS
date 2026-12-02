import 'auth_service.dart';
import 'firestore_repository.dart';

// App-wide services. Top-level variables in Dart are created lazily, on first
// use, which is after Firebase.initializeApp() in main(). Tests assign fakes
// before anything reads them (see test/app_smoke_test.dart).
AuthService authService = AuthService();
FirestoreRepository repo = FirestoreRepository();
