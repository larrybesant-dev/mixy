import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mixvy/services/auth_persistence_service.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirebaseAuth extends Mock implements FirebaseAuth {}

void main() {
  late _MockFirebaseAuth auth;

  setUp(() {
    auth = _MockFirebaseAuth();
  });

  test('uses local persistence when available', () async {
    when(() => auth.setPersistence(Persistence.LOCAL)).thenAnswer((_) async {});

    final result = await FirebaseAuthPersistenceService(auth).configure();

    expect(result, Persistence.LOCAL);
    verify(() => auth.setPersistence(Persistence.LOCAL)).called(1);
    verifyNever(() => auth.setPersistence(Persistence.SESSION));
    verifyNever(() => auth.setPersistence(Persistence.NONE));
  });

  test('falls back from local to session persistence', () async {
    when(() => auth.setPersistence(Persistence.LOCAL))
        .thenThrow(UnsupportedError('IndexedDB is blocked'));
    when(() => auth.setPersistence(Persistence.SESSION))
        .thenAnswer((_) async {});

    final result = await FirebaseAuthPersistenceService(auth).configure();

    expect(result, Persistence.SESSION);
    verifyInOrder([
      () => auth.setPersistence(Persistence.LOCAL),
      () => auth.setPersistence(Persistence.SESSION),
    ]);
    verifyNever(() => auth.setPersistence(Persistence.NONE));
  });

  test('falls back to no persistence when browser storage is blocked',
      () async {
    when(() => auth.setPersistence(Persistence.LOCAL))
        .thenThrow(UnsupportedError('IndexedDB is blocked'));
    when(() => auth.setPersistence(Persistence.SESSION))
        .thenThrow(UnsupportedError('Session storage is blocked'));
    when(() => auth.setPersistence(Persistence.NONE)).thenAnswer((_) async {});

    final result = await FirebaseAuthPersistenceService(auth).configure();

    expect(result, Persistence.NONE);
    verifyInOrder([
      () => auth.setPersistence(Persistence.LOCAL),
      () => auth.setPersistence(Persistence.SESSION),
      () => auth.setPersistence(Persistence.NONE),
    ]);
  });

  test('surfaces the final error when every persistence option fails',
      () async {
    final finalError = StateError('In-memory persistence failed');
    when(() => auth.setPersistence(Persistence.LOCAL))
        .thenThrow(UnsupportedError('IndexedDB is blocked'));
    when(() => auth.setPersistence(Persistence.SESSION))
        .thenThrow(UnsupportedError('Session storage is blocked'));
    when(() => auth.setPersistence(Persistence.NONE)).thenThrow(finalError);

    await expectLater(
      FirebaseAuthPersistenceService(auth).configure(),
      throwsA(same(finalError)),
    );
  });
}
