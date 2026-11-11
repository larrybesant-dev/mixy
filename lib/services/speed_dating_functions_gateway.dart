import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

abstract class SpeedDatingFunctionsGateway {
  Future<Map<String, dynamic>> call(
    String functionName, [
    Map<String, dynamic> data = const <String, dynamic>{},
  ]);
}

class SpeedDatingFunctionsException implements Exception {
  const SpeedDatingFunctionsException({
    required this.code,
    required this.message,
  });

  final String code;
  final String message;

  @override
  String toString() => message;
}

class FirebaseSpeedDatingFunctionsGateway
    implements SpeedDatingFunctionsGateway {
  FirebaseSpeedDatingFunctionsGateway({FirebaseFunctions? functions})
      : _functions = functions ?? FirebaseFunctions.instance;

  final FirebaseFunctions _functions;

  @override
  Future<Map<String, dynamic>> call(
    String functionName, [
    Map<String, dynamic> data = const <String, dynamic>{},
  ]) async {
    final result = await _functions
        .httpsCallable(functionName)
        .call<Map<String, dynamic>>(data);
    return Map<String, dynamic>.from(result.data);
  }
}

abstract class SpeedDatingAuthTokenProvider {
  Future<String> getIdToken();
}

class FirebaseSpeedDatingAuthTokenProvider
    implements SpeedDatingAuthTokenProvider {
  FirebaseSpeedDatingAuthTokenProvider({FirebaseAuth? auth})
      : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  @override
  Future<String> getIdToken() async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const SpeedDatingFunctionsException(
        code: 'unauthenticated',
        message: 'Sign in first.',
      );
    }
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw const SpeedDatingFunctionsException(
        code: 'unauthenticated',
        message: 'Your sign-in session could not be verified.',
      );
    }
    return token;
  }
}

class WindowsHttpsSpeedDatingFunctionsGateway
    implements SpeedDatingFunctionsGateway {
  WindowsHttpsSpeedDatingFunctionsGateway({
    SpeedDatingAuthTokenProvider? tokenProvider,
    http.Client? httpClient,
    this.region = 'us-central1',
    this.projectId = 'mixvy-v2',
  })  : _tokenProvider =
            tokenProvider ?? FirebaseSpeedDatingAuthTokenProvider(),
        _httpClient = httpClient ?? http.Client();

  final SpeedDatingAuthTokenProvider _tokenProvider;
  final http.Client _httpClient;
  final String region;
  final String projectId;

  @override
  Future<Map<String, dynamic>> call(
    String functionName, [
    Map<String, dynamic> data = const <String, dynamic>{},
  ]) async {
    final token = await _tokenProvider.getIdToken();
    final response = await _httpClient.post(
      Uri.https(
        '$region-$projectId.cloudfunctions.net',
        '/$functionName',
      ),
      headers: <String, String>{
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(<String, Object>{'data': data}),
    );

    Object? decodedBody;
    try {
      decodedBody = jsonDecode(response.body);
    } on FormatException {
      throw const SpeedDatingFunctionsException(
        code: 'internal',
        message: 'Speed Dating returned an invalid response.',
      );
    }

    final envelope = decodedBody is Map<String, dynamic> ? decodedBody : null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawError = envelope?['error'];
      final error = rawError is Map<String, dynamic> ? rawError : null;
      throw SpeedDatingFunctionsException(
        code: error?['status'] as String? ?? 'internal',
        message: error?['message'] as String? ??
            'Speed Dating could not be completed.',
      );
    }

    final rawResult = envelope?['result'];
    if (rawResult is! Map) {
      throw const SpeedDatingFunctionsException(
        code: 'internal',
        message: 'Speed Dating returned an invalid result.',
      );
    }
    return Map<String, dynamic>.from(rawResult);
  }
}

SpeedDatingFunctionsGateway createSpeedDatingFunctionsGateway({
  TargetPlatform? platform,
  FirebaseFunctions? functions,
  SpeedDatingAuthTokenProvider? tokenProvider,
  http.Client? httpClient,
}) {
  if ((platform ?? defaultTargetPlatform) == TargetPlatform.windows) {
    return WindowsHttpsSpeedDatingFunctionsGateway(
      tokenProvider: tokenProvider,
      httpClient: httpClient,
    );
  }
  return FirebaseSpeedDatingFunctionsGateway(functions: functions);
}
