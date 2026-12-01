import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mixvy/services/windows_google_oauth_service.dart';

void main() {
  group('Windows Google OAuth', () {
    test('generates a valid PKCE verifier and SHA-256 challenge', () {
      final verifier = generateOAuthRandomValue(
        byteLength: 64,
        random: Random(7),
      );
      final challenge = createPkceChallenge(verifier);

      expect(verifier.length, inInclusiveRange(43, 128));
      expect(verifier, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(challenge, matches(RegExp(r'^[A-Za-z0-9_-]{43}$')));
      expect(challenge, isNot(verifier));
    });

    test('builds the Google authorization URL with PKCE and state', () {
      final redirectUri = Uri.parse('http://127.0.0.1:49152/');
      final uri = buildGoogleAuthorizationUri(
        clientId: 'desktop-client-id',
        redirectUri: redirectUri,
        state: 'expected-state',
        codeChallenge: 'expected-challenge',
      );

      expect(uri.scheme, 'https');
      expect(uri.host, 'accounts.google.com');
      expect(uri.path, '/o/oauth2/v2/auth');
      expect(uri.queryParameters['client_id'], 'desktop-client-id');
      expect(uri.queryParameters['redirect_uri'], redirectUri.toString());
      expect(uri.queryParameters['response_type'], 'code');
      expect(uri.queryParameters['scope'], 'openid email profile');
      expect(uri.queryParameters['state'], 'expected-state');
      expect(uri.queryParameters['code_challenge'], 'expected-challenge');
      expect(uri.queryParameters['code_challenge_method'], 'S256');
    });

    test('accepts a callback only when state and code are valid', () {
      final code = parseGoogleAuthorizationCallback(
        Uri.parse('http://127.0.0.1/?code=auth-code&state=expected'),
        expectedState: 'expected',
      );

      expect(code, 'auth-code');
      expect(
        () => parseGoogleAuthorizationCallback(
          Uri.parse('http://127.0.0.1/?code=auth-code&state=unexpected'),
          expectedState: 'expected',
        ),
        throwsA(
          isA<GoogleOAuthException>().having(
            (error) => error.message,
            'message',
            contains('could not be verified'),
          ),
        ),
      );
    });

    test('reports cancellation from the authorization callback', () {
      expect(
        () => parseGoogleAuthorizationCallback(
          Uri.parse(
            'http://127.0.0.1/?error=access_denied&state=expected',
          ),
          expectedState: 'expected',
        ),
        throwsA(
          isA<GoogleOAuthException>().having(
            (error) => error.message,
            'message',
            'Google Sign-In was cancelled.',
          ),
        ),
      );
    });

    test('returns tokens only after the backend exchange succeeds', () async {
      late String capturedCode;
      late String capturedVerifier;
      late Uri capturedRedirectUri;
      final service = DesktopWindowsGoogleOAuthService(
        codeExchanger: ({
          required code,
          required verifier,
          required redirectUri,
        }) async {
          capturedCode = code;
          capturedVerifier = verifier;
          capturedRedirectUri = redirectUri;
          return const GoogleOAuthTokens(idToken: 'id-token');
        },
      );

      final tokens = await service.codeExchangerForTesting(
        code: 'auth-code',
        verifier: 'code-verifier',
        redirectUri: Uri.parse('http://127.0.0.1:49152/'),
      );

      expect(tokens.idToken, 'id-token');
      expect(capturedCode, 'auth-code');
      expect(capturedVerifier, 'code-verifier');
      expect(
        capturedRedirectUri,
        Uri.parse('http://127.0.0.1:49152/'),
      );
    });

    test('calls the Firebase backend without exposing a client secret',
        () async {
      late http.Request capturedRequest;
      final service = DesktopWindowsGoogleOAuthService(
        httpClient: MockClient((request) async {
          capturedRequest = request;
          return http.Response(
            jsonEncode(<String, Object>{
              'result': <String, String>{'idToken': 'id-token'},
            }),
            200,
          );
        }),
      );

      final tokens = await service.codeExchangerForTesting(
        code: 'auth-code',
        verifier: 'code-verifier',
        redirectUri: Uri.parse('http://127.0.0.1:49152/'),
      );
      final body = jsonDecode(capturedRequest.body) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;

      expect(capturedRequest.url.toString(), windowsGoogleOAuthExchangeUrl);
      expect(data['code'], 'auth-code');
      expect(data['codeVerifier'], 'code-verifier');
      expect(data['redirectUri'], 'http://127.0.0.1:49152/');
      expect(data, isNot(contains('client_secret')));
      expect(tokens.idToken, 'id-token');
    });

    test('surfaces callable backend errors', () async {
      final service = DesktopWindowsGoogleOAuthService(
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode(<String, Object>{
              'error': <String, String>{
                'status': 'FAILED_PRECONDITION',
                'message': 'Google authorization expired. Please try again.',
              },
            }),
            400,
          );
        }),
      );

      await expectLater(
        service.codeExchangerForTesting(
          code: 'expired-code',
          verifier: 'code-verifier',
          redirectUri: Uri.parse('http://127.0.0.1:49152/'),
        ),
        throwsA(
          isA<GoogleOAuthException>().having(
            (error) => error.message,
            'message',
            'Google authorization expired. Please try again.',
          ),
        ),
      );
    });
  });
}
