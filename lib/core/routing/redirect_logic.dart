class RedirectEvaluation {
  const RedirectEvaluation({required this.redirectTo, required this.reason});

  final String? redirectTo;
  final String reason;
}

String initialRouterLocation(String platformRouteName) {
  final uri = Uri.tryParse(platformRouteName.trim());
  if (uri == null) return '/';

  final path = uri.path.isEmpty ? '/' : uri.path;
  final query = uri.hasQuery ? '?${uri.query}' : '';
  final fragment = uri.hasFragment ? '#${uri.fragment}' : '';
  return '$path$query$fragment';
}

bool isWatchOnlyRoomPreview(Uri uri) {
  return uri.path.startsWith('/rooms/room/') &&
      uri.queryParameters['preview'] == '1';
}

RedirectEvaluation evaluateAppRedirectWithReason({
  required String matchedLocation,
  required String? uid,
  required bool authLoading,
  required bool legalStateResolved,
  required bool hasAcceptedLegal,
}) {
  final isAuth = uid != null && uid.isNotEmpty;

  // ── 1. BOOTSTRAP GATE ──────────────────────────────────────────────────────
  // If we are still determining the auth state (e.g. Firebase initializing),
  // we MUST NOT redirect. Redirecting to /auth here would overwrite the deep
  // link URL before the app knows who the user is.
  if (authLoading) {
    return const RedirectEvaluation(
      redirectTo: null,
      reason: 'auth_loading_preserve_location',
    );
  }

  // ── 2. PUBLIC ROUTES ───────────────────────────────────────────────────────
  // Routes that are allowed regardless of auth state.
  final isAuthRoute = matchedLocation == '/auth' ||
      matchedLocation == '/register' ||
      matchedLocation == '/forgot-password';
  final isLegalRoute =
      matchedLocation == '/legal/terms' || matchedLocation == '/legal/privacy';
  final isSupportRoute = matchedLocation == '/support';

  // NO GUEST ACCESS: All room routes require authentication
  final isRoomRoute = false;

  final isPublicRoute =
      isAuthRoute || isLegalRoute || isSupportRoute || isRoomRoute;

  // ── 3. AUTH ROUTE SPECIAL CASE ─────────────────────────────────────────────
  // If user is already signed in, don't let them stay on /auth or /register.
  if (isAuthRoute) {
    return isAuth
        ? const RedirectEvaluation(
            redirectTo: '/home',
            reason: 'signed_in_redirect_to_home',
          )
        : const RedirectEvaluation(
            redirectTo: null,
            reason: 'signed_out_allowed_auth_route',
          );
  }

  // ── 4. PRIVATE ROUTES ──────────────────────────────────────────────────────
  if (!isAuth && !isPublicRoute) {
    return const RedirectEvaluation(
      redirectTo: '/auth',
      reason: 'signed_out_redirect_to_auth',
    );
  }

  // ── 5. AUTHENTICATED NAVIGATION - Allow all main app routes for authenticated users ──
  // This ensures that authenticated users can navigate to all main app tabs
  // including /messages, /rooms, /profile, /speed-dating without being redirected back
  if (isAuth) {
    return const RedirectEvaluation(
      redirectTo: null,
      reason: 'authenticated_allow_navigation',
    );
  }

  return const RedirectEvaluation(
    redirectTo: null,
    reason: 'allow_navigation',
  );
}

String? evaluateAppRedirect({
  required String matchedLocation,
  required String? uid,
  required bool authLoading,
  required bool legalStateResolved,
  required bool hasAcceptedLegal,
}) {
  return evaluateAppRedirectWithReason(
    matchedLocation: matchedLocation,
    uid: uid,
    authLoading: authLoading,
    legalStateResolved: legalStateResolved,
    hasAcceptedLegal: hasAcceptedLegal,
  ).redirectTo;
}
