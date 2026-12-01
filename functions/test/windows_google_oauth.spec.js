const assert = require("node:assert/strict");
const {describe, it} = require("node:test");

const {
  exchangeWindowsGoogleOAuthCodeHandler,
  parseLoopbackRedirectUri,
  WINDOWS_GOOGLE_OAUTH_CLIENT_ID,
  GOOGLE_TOKEN_ENDPOINT,
} = require("../windows_google_oauth");

const validRequest = {
  data: {
    code: "authorization-code",
    codeVerifier: "a".repeat(43),
    redirectUri: "http://127.0.0.1:49152/",
  },
};

describe("Windows Google OAuth exchange", () => {
  it("accepts only a strict IPv4 loopback callback", () => {
    assert.equal(
        parseLoopbackRedirectUri("http://127.0.0.1:49152/"),
        "http://127.0.0.1:49152/",
    );
    for (const redirectUri of [
      "https://127.0.0.1:49152/",
      "http://localhost:49152/",
      "http://127.0.0.1:49152/callback",
      "http://127.0.0.1:49152/?next=evil",
      "http://example.com:49152/",
    ]) {
      assert.throws(
          () => parseLoopbackRedirectUri(redirectUri),
          (error) => error.code === "invalid-argument",
      );
    }
  });

  it("keeps the secret server-side and returns only the ID token", async () => {
    let capturedUrl;
    let capturedOptions;
    const result = await exchangeWindowsGoogleOAuthCodeHandler(validRequest, {
      clientSecret: "server-managed-secret",
      fetchImpl: async (url, options) => {
        capturedUrl = url;
        capturedOptions = options;
        return {
          ok: true,
          json: async () => ({
            access_token: "google-access-token",
            id_token: "google-id-token",
          }),
        };
      },
    });

    const body = new URLSearchParams(capturedOptions.body);
    assert.equal(capturedUrl, GOOGLE_TOKEN_ENDPOINT);
    assert.equal(capturedOptions.method, "POST");
    assert.equal(body.get("client_id"), WINDOWS_GOOGLE_OAUTH_CLIENT_ID);
    assert.equal(body.get("client_secret"), "server-managed-secret");
    assert.equal(body.get("code"), validRequest.data.code);
    assert.equal(body.get("code_verifier"), validRequest.data.codeVerifier);
    assert.equal(body.get("redirect_uri"), validRequest.data.redirectUri);
    assert.deepEqual(result, {idToken: "google-id-token"});
    assert.equal(Object.hasOwn(result, "accessToken"), false);
  });

  it("fails closed when the managed secret is unavailable", async () => {
    await assert.rejects(
        exchangeWindowsGoogleOAuthCodeHandler(validRequest),
        (error) => error.code === "failed-precondition",
    );
  });

  it("maps expired authorization codes to a retryable user message", async () => {
    await assert.rejects(
        exchangeWindowsGoogleOAuthCodeHandler(validRequest, {
          clientSecret: "server-managed-secret",
          fetchImpl: async () => ({
            ok: false,
            json: async () => ({error: "invalid_grant"}),
          }),
        }),
        (error) =>
          error.code === "failed-precondition" &&
          error.message.includes("expired"),
    );
  });
});
