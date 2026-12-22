import { readFile, unlink } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const firebaseOptionsPath = resolve(root, 'lib', 'firebase_options.dart');
const credentialsPath = resolve(root, '.playwright', 'e2e-credentials.json');
const generatedEmailPattern =
  /^mixvy-e2e-\d{13}-[0-9a-f]{6}-w(?:[0-9]|1[0-9])@example\.com$/i;

function readWebApiKey(source) {
  const webOptions = source.match(
    /static const FirebaseOptions web = FirebaseOptions\(([\s\S]*?)\);/,
  )?.[1];
  const apiKey = webOptions?.match(/apiKey:\s*'([^']+)'/)?.[1];
  if (!apiKey) {
    throw new Error(`Could not read the Firebase web API key from ${firebaseOptionsPath}`);
  }
  return apiKey;
}

async function callFirebaseAuth(apiKey, operation, body) {
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:${operation}?key=${apiKey}`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body),
    },
  );
  const result = await response.json();
  if (!response.ok) {
    throw new Error(result.error?.message ?? `Firebase Auth returned HTTP ${response.status}`);
  }
  return result;
}

async function main() {
  if (!existsSync(credentialsPath)) {
    console.log('No provisioned E2E credentials file found; cleanup is not needed.');
    return;
  }

  const [firebaseOptions, credentials] = await Promise.all([
    readFile(firebaseOptionsPath, 'utf8'),
    readFile(credentialsPath, 'utf8').then(JSON.parse),
  ]);
  const apiKey = readWebApiKey(firebaseOptions);
  const accounts = credentials.accounts ?? [];

  for (const account of accounts) {
    if (!generatedEmailPattern.test(account.email ?? '')) {
      throw new Error(`Refusing to delete an account outside the generated E2E format.`);
    }
    const signedIn = await callFirebaseAuth(apiKey, 'signInWithPassword', {
      email: account.email,
      password: account.password,
      returnSecureToken: true,
    });
    await callFirebaseAuth(apiKey, 'delete', { idToken: signedIn.idToken });
    console.log(`Deleted provisioned Firebase test account: ${account.email}`);
  }

  await unlink(credentialsPath);
  console.log(`Deleted ${accounts.length} provisioned Firebase test account(s).`);
}

main().catch((error) => {
  console.error(`Could not delete provisioned Firebase test accounts: ${error.message}`);
  process.exitCode = 1;
});
