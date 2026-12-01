import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

const String windowsGoogleOAuthClientId =
    '770164332233-9ivcnrrg93b6kojg01314ahec6spktia.apps.googleusercontent.com';
const String windowsGoogleOAuthExchangeUrl =
    'https://us-central1-mixvy-v2.cloudfunctions.net/'
    'exchangeWindowsGoogleOAuthCode';

class GoogleOAuthTokens {
  const GoogleOAuthTokens({
    required this.idToken,
  });

  final String idToken;
}

class GoogleOAuthException implements Exception {
  const GoogleOAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class WindowsGoogleOAuthService {
  Future<GoogleOAuthTokens> authenticate();
}

typedef BrowserLauncher = Future<bool> Function(Uri uri);
typedef LoopbackServerBinder = Future<HttpServer> Function();
typedef GoogleOAuthCodeExchanger = Future<GoogleOAuthTokens> Function({
  required String code,
  required String verifier,
  required Uri redirectUri,
});

class DesktopWindowsGoogleOAuthService implements WindowsGoogleOAuthService {
  DesktopWindowsGoogleOAuthService({
    http.Client? httpClient,
    BrowserLauncher? browserLauncher,
    LoopbackServerBinder? serverBinder,
    GoogleOAuthCodeExchanger? codeExchanger,
    this.callbackTimeout = const Duration(minutes: 3),
  })  : _httpClient = httpClient ?? http.Client(),
        _browserLauncher = browserLauncher ?? _launchInSystemBrowser,
        _serverBinder = serverBinder ?? _bindLoopbackServer,
        _codeExchanger = codeExchanger;

  final http.Client _httpClient;
  final BrowserLauncher _browserLauncher;
  final LoopbackServerBinder _serverBinder;
  final GoogleOAuthCodeExchanger? _codeExchanger;
  final Duration callbackTimeout;

  @visibleForTesting
  Future<GoogleOAuthTokens> codeExchangerForTesting({
    required String code,
    required String verifier,
    required Uri redirectUri,
  }) {
    return (_codeExchanger ?? _exchangeAuthorizationCode)(
      code: code,
      verifier: verifier,
      redirectUri: redirectUri,
    );
  }

  @override
  Future<GoogleOAuthTokens> authenticate() async {
    final server = await _serverBinder();
    final redirectUri = Uri.parse('http://127.0.0.1:${server.port}/');
    final state = generateOAuthRandomValue();
    final verifier = generateOAuthRandomValue(byteLength: 64);
    final authorizationUri = buildGoogleAuthorizationUri(
      clientId: windowsGoogleOAuthClientId,
      redirectUri: redirectUri,
      state: state,
      codeChallenge: createPkceChallenge(verifier),
    );

    try {
      final launched = await _browserLauncher(authorizationUri);
      if (!launched) {
        throw const GoogleOAuthException(
          'Could not open the browser for Google Sign-In.',
        );
      }

      final request = await server.first.timeout(
        callbackTimeout,
        onTimeout: () => throw const GoogleOAuthException(
          'Google Sign-In timed out. Please try again.',
        ),
      );

      try {
        final code = parseGoogleAuthorizationCallback(
          request.uri,
          expectedState: state,
        );
        final tokens = await (_codeExchanger ?? _exchangeAuthorizationCode)(
          code: code,
          verifier: verifier,
          redirectUri: redirectUri,
        );
        await _writeBrowserResponse(
          request.response,
          title: 'Sign-in complete',
          message: 'You can close this window and return to MIXVY.',
        );
        return tokens;
      } on GoogleOAuthException catch (error) {
        await _writeBrowserResponse(
          request.response,
          title: 'Sign-in unsuccessful',
          message: error.message,
        );
        rethrow;
      }
    } finally {
      await server.close(force: true);
    }
  }

  Future<GoogleOAuthTokens> _exchangeAuthorizationCode({
    required String code,
    required String verifier,
    required Uri redirectUri,
  }) async {
    final response = await _httpClient.post(
      Uri.parse(windowsGoogleOAuthExchangeUrl),
      headers: const <String, String>{
        'Content-Type': 'application/json',
      },
      body: jsonEncode(<String, Object>{
        'data': <String, String>{
          'code': code,
          'codeVerifier': verifier,
          'redirectUri': redirectUri.toString(),
        },
      }),
    );

    Object? decodedBody;
    try {
      decodedBody = jsonDecode(response.body);
    } on FormatException {
      throw const GoogleOAuthException(
        'Google Sign-In returned an invalid response.',
      );
    }

    final envelope = decodedBody is Map<String, dynamic> ? decodedBody : null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final rawError = envelope?['error'];
      final error = rawError is Map<String, dynamic> ? rawError : null;
      throw GoogleOAuthException(
        error?['message'] as String? ??
            'Google Sign-In could not be completed.',
      );
    }

    final rawResult = envelope?['result'];
    final result = rawResult is Map<String, dynamic> ? rawResult : null;
    final idToken = result?['idToken'];
    if (idToken is! String || idToken.isEmpty) {
      throw const GoogleOAuthException(
        'Google Sign-In did not return the required credential.',
      );
    }
    return GoogleOAuthTokens(idToken: idToken);
  }

  static Future<bool> _launchInSystemBrowser(Uri uri) {
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<HttpServer> _bindLoopbackServer() {
    return HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  }

  static Future<void> _writeBrowserResponse(
    HttpResponse response, {
    required String title,
    required String message,
  }) async {
    final escapedTitle = const HtmlEscape().convert(title);
    final escapedMessage = const HtmlEscape().convert(message);
    response.statusCode = HttpStatus.ok;
    response.headers.contentType = ContentType.html;
    response.write(
      '<!doctype html><html><head><meta charset="utf-8">'
      '<title>$escapedTitle</title></head><body>'
      '<h1>$escapedTitle</h1><p>$escapedMessage</p></body></html>',
    );
    await response.close();
  }
}

@visibleForTesting
String generateOAuthRandomValue({
  int byteLength = 32,
  Random? random,
}) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(byteLength, (_) => source.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

@visibleForTesting
String createPkceChallenge(String verifier) {
  return base64UrlEncode(sha256.convert(utf8.encode(verifier)).bytes)
      .replaceAll('=', '');
}

@visibleForTesting
Uri buildGoogleAuthorizationUri({
  required String clientId,
  required Uri redirectUri,
  required String state,
  required String codeChallenge,
}) {
  return Uri.https(
    'accounts.google.com',
    '/o/oauth2/v2/auth',
    <String, String>{
      'client_id': clientId,
      'redirect_uri': redirectUri.toString(),
      'response_type': 'code',
      'scope': 'openid email profile',
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    },
  );
}

@visibleForTesting
String parseGoogleAuthorizationCallback(
  Uri callbackUri, {
  required String expectedState,
}) {
  final error = callbackUri.queryParameters['error'];
  if (error != null) {
    if (error == 'access_denied') {
      throw const GoogleOAuthException('Google Sign-In was cancelled.');
    }
    final description = callbackUri.queryParameters['error_description'];
    throw GoogleOAuthException(
      description ?? 'Google Sign-In failed: $error',
    );
  }

  if (callbackUri.queryParameters['state'] != expectedState) {
    throw const GoogleOAuthException(
      'Google Sign-In could not be verified. Please try again.',
    );
  }

  final code = callbackUri.queryParameters['code'];
  if (code == null || code.isEmpty) {
    throw const GoogleOAuthException(
      'Google Sign-In did not return an authorization code.',
    );
  }
  return code;
}
