import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mixvy/services/speed_dating_functions_gateway.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirebaseFunctions extends Mock implements FirebaseFunctions {}

class _FakeTokenProvider implements SpeedDatingAuthTokenProvider {
  const _FakeTokenProvider(this.token);

  final String token;

  @override
  Future<String> getIdToken() async => token;
}

void main() {
  group('Windows speed dating functions gateway', () {
    test('uses the callable protocol with Firebase bearer authentication',
        () async {
      late http.Request capturedRequest;
      final gateway = WindowsHttpsSpeedDatingFunctionsGateway(
        tokenProvider: const _FakeTokenProvider('firebase-id-token'),
        httpClient: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode(<String, Object>{
              'result': <String, Object>{
                'candidates': <Object>[],
              },
            }),
            200,
          );
        }),
      );

      final result = await gateway.call('getSpeedDatingCandidates');
      final body = jsonDecode(capturedRequest.body) as Map<String, dynamic>;

      expect(
        capturedRequest.url.toString(),
        'https://us-central1-mixvy-v2.cloudfunctions.net/'
        'getSpeedDatingCandidates',
      );
      expect(
        capturedRequest.headers['authorization'],
        'Bearer firebase-id-token',
      );
      expect(body, <String, Object>{'data': <String, dynamic>{}});
      expect(result['candidates'], isEmpty);
    });

    test('passes queue payloads and parses callable results', () async {
      final gateway = WindowsHttpsSpeedDatingFunctionsGateway(
        tokenProvider: const _FakeTokenProvider('firebase-id-token'),
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          expect(body['data'], <String, dynamic>{'mode': 'video'});
          return http.Response(
            jsonEncode(<String, Object>{
              'result': <String, Object>{
                'matched': true,
                'roomId': 'room-1',
              },
            }),
            200,
          );
        }),
      );

      final result = await gateway.call(
        'joinSpeedDatingQueue',
        <String, dynamic>{'mode': 'video'},
      );

      expect(result['matched'], isTrue);
      expect(result['roomId'], 'room-1');
    });

    test('surfaces callable server errors', () async {
      final gateway = WindowsHttpsSpeedDatingFunctionsGateway(
        tokenProvider: const _FakeTokenProvider('firebase-id-token'),
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode(<String, Object>{
              'error': <String, String>{
                'status': 'UNAUTHENTICATED',
                'message': 'Sign in first.',
              },
            }),
            401,
          );
        }),
      );

      await expectLater(
        gateway.call('joinSpeedDatingQueue'),
        throwsA(
          isA<SpeedDatingFunctionsException>()
              .having((error) => error.code, 'code', 'UNAUTHENTICATED')
              .having((error) => error.message, 'message', 'Sign in first.'),
        ),
      );
    });

    test('selects HTTPS transport only on Windows', () {
      expect(
        createSpeedDatingFunctionsGateway(
          platform: TargetPlatform.windows,
          tokenProvider: const _FakeTokenProvider('firebase-id-token'),
        ),
        isA<WindowsHttpsSpeedDatingFunctionsGateway>(),
      );
      expect(
        createSpeedDatingFunctionsGateway(
          platform: TargetPlatform.android,
          functions: _MockFirebaseFunctions(),
        ),
        isA<FirebaseSpeedDatingFunctionsGateway>(),
      );
    });
  });
}
