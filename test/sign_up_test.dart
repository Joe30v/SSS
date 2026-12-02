import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sss/data/auth_service.dart';
import 'package:sss/data/firestore_repository.dart';

// Firebase signs a new email account in before updateDisplayName has saved
// the name, so the profile is created while `user.displayName` is still null.
void main() {
  test('the profile uses the name from the sign-up form, not the email', () async {
    final db = FakeFirebaseFirestore();
    final user = MockUser(uid: 'u1', email: 'sam@x.com'); // no display name yet
    await FirestoreRepository(db).ensureUserDoc(user, name: 'Sam Smith');
    expect((await db.doc('users/u1').get()).data(), containsPair('name', 'Sam Smith'));
  });

  test('without a name, the profile falls back to the display name, then the email', () async {
    final db = FakeFirebaseFirestore();
    final repo = FirestoreRepository(db);
    await repo.ensureUserDoc(MockUser(uid: 'g', email: 'g@x.com', displayName: 'Gail Google'));
    await repo.ensureUserDoc(MockUser(uid: 'e', email: 'e@x.com'));
    expect((await db.doc('users/g').get())['name'], 'Gail Google');
    expect((await db.doc('users/e').get())['name'], 'e@x.com');
  });

  test('registering hands the typed name over exactly once', () async {
    final auth = AuthService(MockFirebaseAuth());
    await auth.registerWithEmail(' Sam Smith ', 'sam@x.com', 'secret123');
    expect(auth.takeNewAccountName(), 'Sam Smith');
    expect(auth.takeNewAccountName(), isNull, reason: 'a later sign-in must not reuse it');
  });
}
