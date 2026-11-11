import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../services/windows_google_oauth_service.dart';
import 'google_sign_in_helper_stub.dart';

class GoogleSignInHelperMobile implements GoogleSignInHelper {
  GoogleSignInHelperMobile({
    WindowsGoogleOAuthService? windowsGoogleOAuthService,
  }) : _windowsGoogleOAuthService =
            windowsGoogleOAuthService ?? DesktopWindowsGoogleOAuthService();

  final GoogleSignIn _googleSignIn = GoogleSignIn();
  final WindowsGoogleOAuthService _windowsGoogleOAuthService;

  @override
  bool get isSupported =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.windows;

  @override
  Future<void> signInWithGoogle() async {
    if (!isSupported) {
      throw UnsupportedError(
        'Google Sign-In is not supported on ${defaultTargetPlatform.name}',
      );
    }

    try {
      if (defaultTargetPlatform == TargetPlatform.windows) {
        final tokens = await _windowsGoogleOAuthService.authenticate();
        final credential = GoogleAuthProvider.credential(
          idToken: tokens.idToken,
        );
        await FirebaseAuth.instance.signInWithCredential(credential);
        return;
      }

      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();

      if (googleUser == null) {
        return;
      }

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;

      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      debugPrint('Error signing in with Google: $e');
      rethrow;
    }
  }

  @override
  Future<void> completePendingRedirectSignIn() async {
    // Native flows don't require redirect completion.
    return;
  }
}

GoogleSignInHelper getGoogleSignInHelper() => GoogleSignInHelperMobile();
