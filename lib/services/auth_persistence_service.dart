import 'dart:developer' as developer;

import 'package:firebase_auth/firebase_auth.dart';

abstract class AuthPersistenceService {
  Future<Persistence> configure();
}

class FirebaseAuthPersistenceService implements AuthPersistenceService {
  FirebaseAuthPersistenceService(this._auth);

  final FirebaseAuth _auth;

  @override
  Future<Persistence> configure() async {
    const persistenceOptions = <Persistence>[
      Persistence.LOCAL,
      Persistence.SESSION,
      Persistence.NONE,
    ];

    for (final persistence in persistenceOptions) {
      try {
        await _auth.setPersistence(persistence);
        return persistence;
      } catch (error, stackTrace) {
        developer.log(
          'Web auth persistence ${persistence.name} is unavailable',
          name: 'FirebaseAuthPersistenceService',
          error: error,
          stackTrace: stackTrace,
        );
        if (persistence == Persistence.NONE) {
          Error.throwWithStackTrace(error, stackTrace);
        }
      }
    }

    throw StateError('No Firebase Auth persistence option was attempted.');
  }
}
