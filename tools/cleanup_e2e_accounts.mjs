import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const projectId = process.env.GCLOUD_PROJECT || 'mixvy-v2';
const prefix = 'mixvy-e2e-';
const generatedEmailPattern =
  /^mixvy-e2e-\d{13}-[0-9a-f]{6}-w(?:[0-9]|1[0-9])@example\.com$/i;
const generatedUsernamePattern =
  /^mixvy-e2e-\d{13}-[0-9a-f]{6}-w(?:[0-9]|1[0-9])$/i;
const apply = process.argv.includes('--apply');
const confirmedProject = process.argv.includes(`--confirm-project=${projectId}`);
const confirmedPrefix = process.argv.includes(`--confirm-prefix=${prefix}`);

if (apply && (!confirmedProject || !confirmedPrefix)) {
  throw new Error(
    `Apply requires --confirm-project=${projectId} and --confirm-prefix=${prefix}`,
  );
}

const app = initializeApp({ credential: applicationDefault(), projectId });
const auth = getAuth(app);
const firestore = getFirestore(app);

async function listMatchingUsers() {
  const matches = [];
  let pageToken;
  do {
    const page = await auth.listUsers(1000, pageToken);
    for (const user of page.users) {
      const email = user.email?.trim().toLowerCase() ?? '';
      const displayName = user.displayName?.trim() ?? '';
      if (generatedEmailPattern.test(email)) {
        matches.push({ uid: user.uid, email: user.email ?? '', displayName });
      }
    }
    pageToken = page.pageToken;
  } while (pageToken);
  return matches;
}

async function listMatchingProfiles() {
  const matches = new Map();
  const upperBound = `${prefix}\uf8ff`;
  for (const field of ['email', 'username', 'displayName']) {
    const snapshot = await firestore
      .collection('users')
      .where(field, '>=', prefix)
      .where(field, '<=', upperBound)
      .get();
    for (const document of snapshot.docs) {
      const data = document.data();
      const email = data.email?.trim() ?? '';
      const username = data.username?.trim() ?? '';
      const displayName = data.displayName?.trim() ?? '';
      const isGeneratedIdentity =
        generatedEmailPattern.test(email) ||
        generatedUsernamePattern.test(username) ||
        generatedUsernamePattern.test(displayName);
      if (
        !isGeneratedIdentity &&
        data.isTestAccount !== true &&
        data.testAccount !== true
      ) {
        continue;
      }
      matches.set(document.id, {
        uid: document.id,
        email,
        displayName: displayName || username,
      });
    }
  }
  return [...matches.values()];
}

async function deleteDirectProfileDocuments(uid) {
  const collections = [
    'users',
    'profile_public',
    'preferences',
    'verification',
    'wallets',
    'presence',
    'stripe_connect_accounts',
    'beta_feedback',
    'speed_dating_queue',
  ];
  await Promise.all(
    collections.map((collection) =>
      firestore.recursiveDelete(firestore.collection(collection).doc(uid)),
    ),
  );
}

async function main() {
  const authMatches = await listMatchingUsers();
  const profileMatches = await listMatchingProfiles();
  const matchesByUid = new Map();
  for (const user of [...authMatches, ...profileMatches]) {
    matchesByUid.set(user.uid, user);
  }
  const matches = [...matchesByUid.values()];
  console.log(
    JSON.stringify(
      {
        projectId,
        prefix,
        apply,
        authCount: authMatches.length,
        profileCount: profileMatches.length,
        count: matches.length,
        matches,
      },
      null,
      2,
    ),
  );
  if (!apply || matches.length === 0) {
    console.log(
      apply ? 'No matching accounts found.' : 'Dry run only; no records were deleted.',
    );
    return;
  }

  for (const user of matches) {
    const profile = await firestore.collection('users').doc(user.uid).get();
    const data = profile.data();
    const profileEmail = data?.email?.trim().toLowerCase() ?? '';
    const profileUsername = data?.username?.trim().toLowerCase() ?? '';
    const profileDisplayName = data?.displayName?.trim().toLowerCase() ?? '';
    if (
      profile.exists &&
      !generatedEmailPattern.test(profileEmail) &&
      !generatedUsernamePattern.test(profileUsername) &&
      !generatedUsernamePattern.test(profileDisplayName) &&
      data?.isTestAccount !== true &&
      data?.testAccount !== true
    ) {
      throw new Error(
        `Refusing to delete ${user.uid}: Firestore identity does not match ${prefix}`,
      );
    }
    if (authMatches.some((authUser) => authUser.uid === user.uid)) {
      await auth.deleteUser(user.uid);
      console.log(`Deleted Firebase Auth account ${user.uid} (${user.email}).`);
    }
    await deleteDirectProfileDocuments(user.uid);
    console.log(`Deleted direct Firestore profile records for ${user.uid}.`);
  }
  console.log(
    'Firestore cleanup continues through the deployed cleanupDeletedUser trigger.',
  );
}

main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
