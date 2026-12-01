const {HttpsError} = require("firebase-functions/v2/https");
const nodeFetch = require("node-fetch");

const WINDOWS_GOOGLE_OAUTH_CLIENT_ID =
  "770164332233-9ivcnrrg93b6kojg01314ahec6spktia.apps.googleusercontent.com";
const GOOGLE_TOKEN_ENDPOINT = "https://oauth2.googleapis.com/token";
const PKCE_VERIFIER_PATTERN = /^[A-Za-z0-9._~-]{43,128}$/;

function parseRequiredString(value, fieldName, maxLength) {
  const normalized = typeof value === "string" ? value.trim() : "";
  if (!normalized) {
    throw new HttpsError("invalid-argument", `${fieldName} is required.`);
  }
  if (normalized.length > maxLength) {
    throw new HttpsError("invalid-argument", `${fieldName} is too long.`);
  }
  return normalized;
}

function parseLoopbackRedirectUri(value) {
  const normalized = parseRequiredString(value, "redirectUri", 128);
  let redirectUri;
  try {
    redirectUri = new URL(normalized);
  } catch (_) {
    throw new HttpsError("invalid-argument", "redirectUri is invalid.");
  }

  const port = Number(redirectUri.port);
  if (
    redirectUri.protocol !== "http:" ||
    redirectUri.hostname !== "127.0.0.1" ||
    redirectUri.pathname !== "/" ||
    redirectUri.search ||
    redirectUri.hash ||
    redirectUri.username ||
    redirectUri.password ||
    !Number.isInteger(port) ||
    port < 1 ||
    port > 65535
  ) {
    throw new HttpsError(
        "invalid-argument",
        "redirectUri must be a local loopback callback.",
    );
  }
  return redirectUri.toString();
}

async function exchangeWindowsGoogleOAuthCodeHandler(request, deps = {}) {
  const code = parseRequiredString(request.data?.code, "code", 4096);
  const codeVerifier = parseRequiredString(
      request.data?.codeVerifier,
      "codeVerifier",
      128,
  );
  if (!PKCE_VERIFIER_PATTERN.test(codeVerifier)) {
    throw new HttpsError("invalid-argument", "codeVerifier is invalid.");
  }
  const redirectUri = parseLoopbackRedirectUri(request.data?.redirectUri);

  const clientSecret = deps.clientSecret;
  if (typeof clientSecret !== "string" || !clientSecret.trim()) {
    throw new HttpsError(
        "failed-precondition",
        "Windows Google Sign-In is not configured.",
    );
  }

  const fetchImpl = deps.fetchImpl || nodeFetch;
  let response;
  try {
    response = await fetchImpl(GOOGLE_TOKEN_ENDPOINT, {
      method: "POST",
      headers: {"Content-Type": "application/x-www-form-urlencoded"},
      body: new URLSearchParams({
        client_id: WINDOWS_GOOGLE_OAUTH_CLIENT_ID,
        client_secret: clientSecret,
        code,
        code_verifier: codeVerifier,
        grant_type: "authorization_code",
        redirect_uri: redirectUri,
      }).toString(),
    });
  } catch (_) {
    throw new HttpsError(
        "unavailable",
        "Google Sign-In is temporarily unavailable.",
    );
  }

  let payload;
  try {
    payload = await response.json();
  } catch (_) {
    throw new HttpsError(
        "internal",
        "Google Sign-In returned an invalid response.",
    );
  }

  if (!response.ok) {
    const code = payload && typeof payload.error === "string" ?
      payload.error :
      null;
    if (code === "invalid_grant") {
      throw new HttpsError(
          "failed-precondition",
          "Google authorization expired. Please try again.",
      );
    }
    throw new HttpsError(
        "internal",
        "Google Sign-In could not be completed.",
    );
  }

  const idToken = payload && typeof payload.id_token === "string" ?
    payload.id_token :
    "";
  if (!idToken) {
    throw new HttpsError(
        "internal",
        "Google Sign-In did not return the required credential.",
    );
  }

  return {idToken};
}

module.exports = {
  exchangeWindowsGoogleOAuthCodeHandler,
  parseLoopbackRedirectUri,
  WINDOWS_GOOGLE_OAUTH_CLIENT_ID,
  GOOGLE_TOKEN_ENDPOINT,
};
